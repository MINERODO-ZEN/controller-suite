-- Adaptive triggers of the DualSense, by weapon and by the action bound to each trigger.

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

-- Trigger travel at which the button counts as pressed and as released, or nil for the usual values.
function ConSuite.TriggerPoints( pad, id )
    if pad.slot == sentSlot and points[id] then return points[id][1], points[id][2] end
end

local function hasAmmo( ply, weapon, kind )
    if kind ~= "secondary" and weapon:Clip1() >= 0 then return weapon:Clip1() > 0 end
    local ammo = kind == "secondary" and weapon:GetSecondaryAmmoType() or weapon:GetPrimaryAmmoType()
    return ammo < 0 or ply:GetAmmoCount( ammo ) > 0
end

local function strength( value )
    return math.Clamp( math.Round( value * ConSuite.cvars.triggers:GetFloat() ), 1, 8 )
end

local function chooseEffect( ply, id, state, inMenu )
    if inMenu or not ConSuite.UsingPad or not ConSuite.cvars.enabled:GetBool() or ConSuite.cvars.triggers:GetFloat() <= 0
        or not system.HasFocus() or not ply:Alive() or ply:InVehicle() or ConSuite.WheelOpen() then return OFF end
    local weapon = ply:GetActiveWeapon()
    local profile = IsValid( weapon ) and PROFILES[weapon:GetClass()]
    local effect = profile and profile[GetConVar( "consuite_tap_" .. id ):GetString()]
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

function ConSuite.UpdateTriggers( state, inMenu )
    local pad = ConSuite.GetPad()
    local slot = pad and pad.type == "ps5" and pad.slot or nil
    if slot ~= sentSlot then sent, points, sentSlot = {}, {}, slot end
    if not slot then return end
    for id in pairs( SIDES ) do send( slot, id, chooseEffect( LocalPlayer(), id, state, inMenu ) ) end
end

-- The pad keeps its last effect after the game is gone.
hook.Add( "ShutDown", "ConSuite.Triggers", function()
    if not sentSlot then return end
    for id in pairs( SIDES ) do send( sentSlot, id, OFF ) end
end )
