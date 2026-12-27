-- The binary module sets the global `consuite`. The addon uses `ConSuite`.
ConSuite = ConSuite or {}

local files = { "cl_settings", "cl_style", "cl_device", "cl_actions", "cl_wheel", "cl_physgun", "cl_toolgun", "cl_navigate", "cl_cursor", "cl_spawndata", "cl_spawnmenu", "cl_padmodel", "cl_settingsmenu", "cl_move", "cl_haptics", "cl_feedback", "cl_triggers" }

for _, name in ipairs( files ) do
    local path = "consuite/" .. name .. ".lua"
    if SERVER then AddCSLuaFile( path ) else include( path ) end
end

for _, name in ipairs( { "sh_noclip", "sh_explosions" } ) do
    AddCSLuaFile( "consuite/" .. name .. ".lua" )
    include( "consuite/" .. name .. ".lua" )
end
