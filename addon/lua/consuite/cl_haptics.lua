-- Audio haptics: the game's own sounds, filtered by the module and played on the DualSense's actuators.
-- Needs the pad's USB audio device, so a cable or a program that emulates a wired pad.

local RETRY_INTERVAL = 5
local RELOAD_TONE = 150      -- Hz
local EXPLOSION_EXTRA = 40   -- Hz above the low-pass setting
local NEAR, SIDE = 100, 300  -- units: explosions within NEAR hit both grips, from SIDE on the direction counts fully

-- Seconds of continuous fire until an automatic weapon is at full strength, here and in cl_triggers.lua.
ConSuite.FireRamp = { smg = 2.7, rifle = 2 }
local RAMP_FROM = 0.35       -- share of the volume at the first shot
local BURST_GAP = 0.2        -- seconds without a shot that end a burst

-- sound: sound script name. time: seconds kept. gain: share of the volume setting. extra: Hz above the low-pass setting.
local EFFECTS = {
    pistol = { sound = "Weapon_Pistol.Single", time = 0.18, extra = 140 },
    magnum = { sound = "Weapon_357.Single", time = 0.3 },
    smg = { sound = "Weapon_SMG1.Single", time = 0.09, extra = 90 },
    rifle = { sound = "Weapon_AR2.Single", time = 0.12 },
    shotgun = { sound = "Weapon_Shotgun.Single", time = 0.35 },
    shotgun_double = { sound = "Weapon_Shotgun.Double", time = 0.5 },
    crossbow = { sound = "Weapon_Crossbow.Single", time = 0.25 },
    launcher = { sound = "Weapon_SMG1.Double", time = 0.3 },
    rocket = { sound = "Weapon_RPG.Single", time = 0.35, gain = 0.7 },
    energy_ball = { sound = "Weapon_IRifle.Single", time = 0.5 },
    gravity_gun = { sound = "Weapon_PhysCannon.Launch", time = 0.35 },
    gravity_pickup = { sound = "Weapon_PhysCannon.Pickup", time = 0.35, gain = 0.7 },
    melee_hit = { sound = "Weapon_Crowbar.Melee_HitWorld", time = 0.15, gain = 0.7 },
    stun_hit = { sound = "Weapon_StunStick.Melee_HitWorld", time = 0.2, gain = 0.7 },
    swing = { sound = "Weapon_Crowbar.Single", time = 0.1, gain = 0.2 },
    throw = { sound = "WeaponFrag.Throw", time = 0.08, gain = 0.2 },
    light = { sound = "WeaponFrag.Throw", time = 0.1, gain = 0.35 },
    explosion = { sound = "BaseExplosionEffect.Sound", time = 1, gain = 0.9, extra = EXPLOSION_EXTRA },
    ball_explosion = { sound = "NPC_CombineBall.Explosion", time = 0.8, gain = 0.9, extra = EXPLOSION_EXTRA },
    ball_bounce = { sound = "NPC_CombineBall.Impact", time = 0.2, gain = 0.7 },
    ball_kill = { sound = "NPC_CombineBall.KillImpact", time = 0.6, gain = 0.8 },
}
for _, name in ipairs( {
    "Weapon_Pistol.Reload", "Weapon_SMG1.Reload", "Weapon_AR2.Reload_Rotate", "Weapon_AR2.Reload_Push",
    "Weapon_357.OpenLoader", "Weapon_357.RemoveLoader", "Weapon_357.ReplaceLoader", "Weapon_357.Spin",
    "Weapon_Shotgun.Reload", "Weapon_Shotgun.Special1", "Weapon_Crossbow.BoltElectrify",
} ) do EFFECTS[name] = { sound = name, reload = true } end
EFFECTS["Weapon_Crossbow.BoltElectrify"].gain = 0.6

local queue = {}             -- clips still to load, one per frame
local loaded = {}            -- effect name -> clip names
local rebuildAt
local nextTry = 0
local moving = {}            -- playing explosions, which follow the view
local reloading              -- id of the last reload clip

local function available()
    local pad = ConSuite.GetPad()
    return pad and pad.type == "ps5" and consuite.StartAudio ~= nil
end

local function fillQueue()
    queue, loaded, rebuildAt = {}, {}, nil
    for name, effect in pairs( EFFECTS ) do
        loaded[name] = {}
        local script = sound.GetProperties( effect.sound )
        local files = script and script.sound or {}
        if isstring( files ) then files = { files } end
        for i, path in ipairs( files ) do table.insert( queue, { name = name, effect = effect, clip = name .. "/" .. i, path = path } ) end
    end
end

local function loadNext()
    local item = table.remove( queue )
    if not item then return end
    -- Sound characters such as ) and ^ come before the path.
    local data = file.Read( "sound/" .. item.path:gsub( "^[^%w_/\\]+", "" ), "GAME" )
    if not data then return end -- some scripts name files that do not exist
    local effect, ok = item.effect
    if effect.reload then
        ok = consuite.AddClip( item.clip, data, RELOAD_TONE )
    else
        ok = consuite.AddClip( item.clip, data, ConSuite.cvars.haptic_lowpass:GetFloat() + ( effect.extra or 0 ), effect.time )
    end
    if ok then table.insert( loaded[item.name], item.clip ) end
end

-- True while audio haptics are chosen and the pad's audio device is open.
function ConSuite.HapticsActive()
    return ConSuite.cvars.feedback:GetInt() == 2 and available() and consuite.AudioState() == "running"
end

function ConSuite.HapticsStatus()
    if ConSuite.cvars.feedback:GetInt() ~= 2 then return end
    if not consuite or not consuite.StartAudio then return "Audio haptics need a newer module." end
    if not available() then return "Audio haptics need a DualSense. Using rumble." end
    local state, details = consuite.AudioState()
    if state == "running" then return "Audio haptics: " .. details end
    if state == "failed" then return "Audio haptics: " .. details .. ". Using rumble. The pad must be wired, or emulated as wired." end
end

local function place( pos )
    local offset = pos - EyePos()
    local distance = offset:Length()
    if distance <= NEAR then return 0 end
    return offset:Dot( EyeAngles():Right() ) / distance * math.min( ( distance - NEAR ) / ( SIDE - NEAR ), 1 )
end

local burst, burstStart, lastShot

local function fireRamp( name )
    local length, now = ConSuite.FireRamp[name], RealTime()
    if not length then return 1 end
    if burst ~= name or now - lastShot > BURST_GAP then burst, burstStart = name, now end
    lastShot = now
    return RAMP_FROM + ( 1 - RAMP_FROM ) * math.min( ( now - burstStart ) / length, 1 )
end

function ConSuite.PlayHaptic( name, scale, pos )
    local effect, choices = EFFECTS[name], loaded[name]
    if not effect or not choices or #choices == 0 then return end
    local gain = ConSuite.cvars.haptic_volume:GetFloat() * ( effect.gain or 1 ) * ( scale or 1 ) * fireRamp( name )
    if effect.reload then gain = gain * ConSuite.cvars.haptic_reload:GetFloat() end
    if gain <= 0 then return end
    local id = consuite.PlayClip( choices[math.random( #choices )], gain, pos and place( pos ) or 0 )
    if effect.reload then reloading = id end
    if pos and id ~= 0 then table.insert( moving, { id = id, gain = gain, pos = pos } ) end
end

-- For a reload that was interrupted.
function ConSuite.StopReloadHaptic()
    if reloading then consuite.AdjustClip( reloading, 0, 0 ) end
    reloading = nil
end

function ConSuite.UpdateHaptics()
    if not consuite.StartAudio then return end
    local state = consuite.AudioState()
    if ConSuite.cvars.feedback:GetInt() ~= 2 or not ConSuite.cvars.enabled:GetBool() or not available() then
        if state ~= "closed" then consuite.StopAudio() end
        nextTry = 0
        return
    end
    if state ~= "running" then
        if state ~= "opening" and RealTime() >= nextTry then
            nextTry = RealTime() + RETRY_INTERVAL
            consuite.StartAudio()
        end
        return
    end

    if not next( loaded ) or rebuildAt and RealTime() >= rebuildAt then fillQueue() end
    loadNext()
    for i = #moving, 1, -1 do
        local item = moving[i]
        if not consuite.AdjustClip( item.id, item.gain, place( item.pos ) ) then table.remove( moving, i ) end
    end
end

-- The clips are filtered when they load.
cvars.AddChangeCallback( "consuite_haptic_lowpass", function() rebuildAt = RealTime() + 0.3 end, "ConSuite.Haptics" )
