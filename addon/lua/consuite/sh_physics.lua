-- Haptics for props that hit, break, scrape and roll nearby, for things that fall into water, and for bullets of others.
--
-- The server plays these sounds, and clients get no hook call for them, so the server forwards them. Debris that only
-- exists on the client is handled there. Impacts and breaking are single sounds with a position. Scraping and rolling
-- are loops on the prop: the hook reports their start and volume changes but not their end, so while one runs the
-- server watches the prop's contacts.
-- Bullet impacts come from the bullets instead, because only those tell who fired.

local RANGE = { impact = 700, breaking = 1000, scrape = 500, bullet = 500 } -- units
local FULL = { impact = 0.6, breaking = 0.8, scrape = 0.25, bullet = 1 } -- the engine's loudest volume of each kind
local STRENGTH = 0.8         -- share of the setting
local LEAST = 0.04           -- level below which nothing is sent or played
local KINDS = { "impact", "breaking", "bullet" }
local KIND_IDS = { impact = 1, breaking = 2, bullet = 3 }
local CHANGE_VOLUME, CHANGE_PITCH = 1, 2 -- sound flags

-- Returns the kind and the file, or nil.
local function classify( data )
    local path = ( data.SoundName or "" ):lower():gsub( "\\", "/" ):gsub( "^[^%w_/]+", "" )
    if path:find( "water/water_splash", 1, true ) then return "impact", path end
    if not path:find( "^physics/" ) and not path:find( "vehicle_impact", 1, true ) then return end
    if path:find( "bullet", 1, true ) then return end
    if bit.band( data.Flags or 0, CHANGE_VOLUME ) ~= 0 then
        if not IsValid( data.Entity ) then return end
        if path:find( "loop", 1, true ) or path:find( "scrape", 1, true ) or path:find( "roll", 1, true ) then return "scrape", path end
        -- Some materials scrape with their impact sounds. Every start counts as one hit.
        if bit.band( data.Flags, CHANGE_PITCH ) == 0 then return "impact", path end
        return
    end
    -- Bullet holes use the impact sounds of the material too, on another channel.
    if not IsValid( data.Entity ) and data.Channel ~= CHAN_STATIC then return end
    return path:find( "break", 1, true ) and "breaking" or "impact", path
end

local function soundPos( data )
    return data.Pos or IsValid( data.Entity ) and data.Entity:WorldSpaceCenter() or nil
end

local function levelOf( kind, volume, distance )
    return math.min( volume / FULL[kind], 1 ) * math.max( 1 - distance / RANGE[kind], 0 )
end

if SERVER then
    local MOST_HITS = 3          -- per player and tick, the strongest ones
    local MOST_SCRAPES = 3       -- per player
    local SCRAPE_INTERVAL = 0.05
    local SCRAPE_FORGET = 1      -- seconds without contact
    local SLOW, FAST = 10, 300   -- units per second: no scraping, full strength

    util.AddNetworkString( "consuite_hits" )
    util.AddNetworkString( "consuite_scrape" )

    local hits = {}              -- since the last tick
    local scrapes = {}           -- [entity] = { path, volume, contact time }
    local nextScrape = 0

    hook.Add( "EntityEmitSound", "ConSuite.Physics", function( data )
        local kind, path = classify( data )
        if kind == "scrape" then
            scrapes[data.Entity] = { path = path, volume = data.Volume or 0, contact = CurTime() }
        elseif kind then
            local pos = soundPos( data )
            if pos then table.insert( hits, { kind = kind, path = path, volume = data.Volume or 0, pos = pos } ) end
        end
    end )

    local bulletSounds = {}      -- [surface index] = files

    local function bulletSound( surface )
        local files = bulletSounds[surface]
        if not files then
            local data = util.GetSurfaceData( surface )
            local script = data and data.bulletImpactSound and sound.GetProperties( data.bulletImpactSound )
            files = script and script.sound or {}
            if isstring( files ) then files = { files } end
            bulletSounds[surface] = files
        end
        return files[math.random( math.max( #files, 1 ) )]
    end

    -- Runs once per pellet.
    hook.Add( "PostEntityFireBullets", "ConSuite.Physics", function( entity, data )
        local trace = data.Trace
        if not trace or not trace.Hit or trace.HitSky then return end
        local path = bulletSound( trace.SurfaceProps or 0 )
        if not path then return end
        local shooter = IsValid( data.Attacker ) and data.Attacker or entity
        if IsValid( shooter ) and not shooter:IsPlayer() and IsValid( shooter:GetOwner() ) then shooter = shooter:GetOwner() end
        table.insert( hits, { kind = "bullet", path = path, volume = 1, pos = trace.HitPos, shooter = shooter } )
    end )

    -- The strongest entries for a player, with their level. Nobody gets their own bullets.
    local function strongest( list, ply, most )
        local found, eye = {}, ply:EyePos()
        for _, item in ipairs( list ) do
            local level = item.shooter ~= ply and levelOf( item.kind, item.volume, eye:Distance( item.pos ) ) or 0
            if level >= LEAST then table.insert( found, { item = item, level = level } ) end
        end
        table.sort( found, function( a, b ) return a.level > b.level end )
        for i = #found, most + 1, -1 do found[i] = nil end
        return found
    end

    local function sendHits()
        for _, ply in player.Iterator() do
            local found = strongest( hits, ply, MOST_HITS )
            if #found > 0 then
                net.Start( "consuite_hits", true )
                net.WriteUInt( #found, 4 )
                for _, entry in ipairs( found ) do
                    net.WriteUInt( KIND_IDS[entry.item.kind], 2 )
                    net.WriteString( entry.item.path )
                    net.WriteFloat( entry.item.volume )
                    net.WriteVector( entry.item.pos )
                end
                net.Send( ply )
            end
        end
        hits = {}
    end

    -- Speed of the fastest part that touches something, or nil. Ragdolls have many parts.
    local function contactSpeed( entity )
        local speed
        for i = 0, entity:GetPhysicsObjectCount() - 1 do
            local object = entity:GetPhysicsObjectNum( i )
            if IsValid( object ) and not object:IsAsleep() and #( object:GetFrictionSnapshot() or {} ) > 0 then
                speed = math.max( speed or 0, object:GetVelocity():Length() )
            end
        end
        return speed
    end

    local function sendScrapes()
        local now, list = CurTime(), {}
        for entity, scrape in pairs( scrapes ) do
            local speed = IsValid( entity ) and contactSpeed( entity )
            if speed and speed > SLOW then
                scrape.contact = now
                table.insert( list, {
                    kind = "scrape", entity = entity, path = scrape.path, pos = entity:WorldSpaceCenter(),
                    volume = scrape.volume * math.min( speed / FAST, 1 ),
                } )
            elseif not IsValid( entity ) or now - scrape.contact > SCRAPE_FORGET then
                scrapes[entity] = nil
            end
        end
        if #list == 0 then return end
        for _, ply in player.Iterator() do
            local found = strongest( list, ply, MOST_SCRAPES )
            if #found > 0 then
                net.Start( "consuite_scrape", true )
                net.WriteUInt( #found, 4 )
                for _, entry in ipairs( found ) do
                    net.WriteUInt( entry.item.entity:EntIndex(), 16 )
                    net.WriteString( entry.item.path )
                    net.WriteFloat( entry.item.volume )
                    net.WriteVector( entry.item.pos )
                end
                net.Send( ply )
            end
        end
    end

    hook.Add( "Tick", "ConSuite.Physics", function()
        if #hits > 0 then sendHits() end
        if CurTime() < nextScrape or not next( scrapes ) then return end
        nextScrape = CurTime() + SCRAPE_INTERVAL
        sendScrapes()
    end )
    return
end

local MERGE_TIME = 0.04      -- the same file again within this is one hit
local lastTime = {}

local function play( kind, path, volume, pos )
    local level = levelOf( kind, volume, EyePos():Distance( pos ) ) * STRENGTH * ConSuite.cvars.physics:GetFloat()
    if level < LEAST or RealTime() - ( lastTime[path] or 0 ) < MERGE_TIME then return end
    lastTime[path] = RealTime()
    ConSuite.PlayPhysics( kind, path, level, pos )
end

hook.Add( "EntityEmitSound", "ConSuite.Physics", function( data )
    local kind, path = classify( data )
    local pos = kind and kind ~= "scrape" and soundPos( data )
    if pos then play( kind, path, data.Volume or 0, pos ) end
end )

net.Receive( "consuite_hits", function()
    for _ = 1, net.ReadUInt( 4 ) do
        local kind, path, volume, pos = KINDS[net.ReadUInt( 2 )], net.ReadString(), net.ReadFloat(), net.ReadVector()
        if kind then play( kind, path, volume, pos ) end
    end
end )

net.Receive( "consuite_scrape", function()
    for _ = 1, net.ReadUInt( 4 ) do
        local index, path, volume, pos = net.ReadUInt( 16 ), net.ReadString(), net.ReadFloat(), net.ReadVector()
        ConSuite.HoldPhysics( index, path, levelOf( "scrape", volume, EyePos():Distance( pos ) ) * STRENGTH * ConSuite.cvars.physics:GetFloat(), pos )
    end
end )
