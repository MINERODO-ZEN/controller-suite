-- Checks that the module survives a map change, which unloads and reopens it.
if SERVER then
    util.AddNetworkString( "consuite_test_map" )
    net.Receive( "consuite_test_map", function() RunConsoleCommand( "changelevel", "gm_flatgrass" ) end )
    return
end

hook.Add( "InitPostEntity", "consuite_test", function()
    timer.Simple( 2, function()
        file.Append( "consuite_test.txt", game.GetMap() .. ": module " .. tostring( consuite and consuite.ready ) .. ", polls " .. consuite.Poll() .. ", " .. ConSuite.StatusText() .. "\n" )
        if game.GetMap() == "gm_flatgrass" then file.Append( "consuite_test.txt", "DONE\n" ) return end
        net.Start( "consuite_test_map" ) net.SendToServer()
    end )
end )
