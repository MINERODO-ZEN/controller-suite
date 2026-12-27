-- Controller spawn menu: opening, moving, spawning from every tab.
-- Saved as data/consuite_test_shot_<name>.jpg.
local function shot( name )
    hook.Add( "PostRender", "consuite_test_shot", function()
        hook.Remove( "PostRender", "consuite_test_shot" )
        file.Write( "consuite_test_shot_" .. name .. ".jpg", render.Capture( { format = "jpeg", quality = 85, x = 0, y = 0, w = ScrW(), h = ScrH() } ) )
    end )
    wait( 0.1 )
end

local function run()
    if not begin() then return end
    local ply = LocalPlayer()
    RunConsoleCommand( "consuite_preset", "default" ) faceOpen() wait( 0.3 )
    local spawned = {}
    local realSpawn = ConSuite.SpawnItem
    ConSuite.SpawnItem = function( item ) table.insert( spawned, item.type .. " " .. item.name ) return realSpawn( item ) end
    local function props() return #ents.FindByClass( "prop_physics" ) + #ents.FindByClass( "prop_ragdoll" ) + #ents.FindByClass( "prop_effect" ) end

    tap( "left", 0.1 ) wait( 0.6 )
    check( "opens", ConSuite.SpawnMenuOpen() and not g_SpawnMenu:IsVisible() )
    check( "no cursor", not vgui.CursorVisible() )
    local yaw, pos = ply:EyeAngles().y, ply:GetPos()
    pad.rx, pad.ly = 1, 1 wait( 0.4 ) pad.rx, pad.ly = 0, 0 wait( 0.2 )
    check( "player does not move or turn", ply:EyeAngles().y == yaw and ply:GetPos():Distance( pos ) < 1 )
    for i, tab in ipairs( ConSuite.SpawnTabs ) do
        local start, categories = SysTime(), tab.get()
        local items = 0
        for _, category in ipairs( categories ) do items = items + #category.items end
        check( tab.id .. " has content", items > 0, #categories .. " categories, " .. items .. " items, read in " .. math.Round( ( SysTime() - start ) * 1000 ) .. " ms" )
        if i > 1 then tap( "rb", 0.05 ) wait( 0.5 ) end
        wait( 0.7 ) shot( tab.id )
        if tab.id == "props" then
            local before = props()
            tap( "x", 0.05 ) wait( 0.6 )
            check( "X spawns and stays", props() == before + 1 and ConSuite.SpawnMenuOpen(), spawned[#spawned] )
        elseif tab.id ~= "npcs" then
            local before = #spawned
            tap( "x", 0.05 ) wait( 0.4 )
            check( "X spawns from " .. tab.id, #spawned == before + 1, spawned[#spawned] )
        end
    end
    tap( "rb", 0.05 ) wait( 0.3 ) tap( "rt", 0.05 ) wait( 0.3 ) tap( "right", 0.05 ) tap( "down", 0.05 ) wait( 1 ) shot( "moved" )
    local before = props()
    tap( "a", 0.05 ) wait( 0.6 )
    check( "A spawns and closes", props() == before + 1 and not ConSuite.SpawnMenuOpen(), spawned[#spawned] )
    check( "A does not jump", ply:IsOnGround() )
    tap( "left", 0.05 ) wait( 0.3 ) tap( "b", 0.05 ) wait( 0.3 )
    check( "B closes", not ConSuite.SpawnMenuOpen() )
    log( "failures", failures, "focus at end", system.HasFocus() )
end

start( run )
