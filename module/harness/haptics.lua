-- Streams Bluetooth haptics while SDL keeps polling and sending trigger and LED reports.
for _ = 1, 60 do
    if consuite.Poll() > 0 then break end
    sleep( 50 )
end

local slot
for _, p in ipairs( consuite.GetPads() ) do
    print( p.slot, p.name, p.type, p.transport )
    if p.type == "ps5" and not p.steam_virtual then slot = p.slot end
end
if not slot then print( "SKIPPED: no DualSense connected" ) return end

print( "start", consuite.StartHaptics( slot ) )
local s, polls = {}, 0
local function run( ms )
    for _ = 1, ms / 10 do
        consuite.Poll()
        if consuite.GetState( slot, s ) then polls = polls + 1 end
        sleep( 10 )
    end
end
local function stats( label )
    local h = consuite.HapticStats()
    print( label, "sent=" .. h.sent, "failed=" .. h.failed, ( "max_gap=%.1fms" ):format( h.max_gap_ms ), "polls=" .. polls )
end

print( "1: left, right, both" )
consuite.PlayTone( 60, 1, 0, 700 ) run( 1000 )
consuite.PlayTone( 60, 0, 1, 700 ) run( 1000 )
consuite.PlayTone( 160, 1, 1, 700 ) run( 1000 )
stats( "stream only" )

print( "2: tone with trigger and LED reports at the same time" )
consuite.PlayTone( 90, 0.8, 0.8, 4000 )
print( "R2 weapon", consuite.SetTrigger( slot, true, 2, 2, 5, 8 ) )
print( "L2 feedback", consuite.SetTrigger( slot, false, 1, 3, 6 ) )
for i = 1, 20 do
    consuite.SetLED( slot, i % 2 * 255, 0, 255 )
    run( 200 )
end
stats( "with SDL reports" )

print( "3: SDL rumble, then haptics again" )
print( "rumble", consuite.Rumble( slot, 0.5, 0.5, 500 ) )
run( 1000 )
consuite.PlayTone( 60, 1, 1, 1000 ) run( 1200 )
stats( "after rumble" )

consuite.SetTrigger( slot, true, 0 )
consuite.SetTrigger( slot, false, 0 )
run( 100 )
consuite.StopHaptics()
print( "bad trigger params", consuite.SetTrigger( slot, true, 2, 9, 1, 1 ) )
