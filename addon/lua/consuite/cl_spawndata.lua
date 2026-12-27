-- Content for the controller spawn menu, read from the same lists as the stock one.
--
-- ConSuite.SpawnTabs = { { id, name, get() }, ... }; get() returns the categories:
--   { name, depth, items = { { type, name, sortName, data, model or material, info, admin }, ... } }
-- `type` and `data` are what the stock menu's content types take, so that spawning works as it does there.

local OTHER = "#spawnmenu.category.other"

local function phrase( text ) return language.GetPhrase( tostring( text or "" ) ) end

local function infoText( ... )
    local lines = {}
    for _, text in ipairs( { ... } ) do
        if isstring( text ) and text ~= "" then table.insert( lines, phrase( text ) ) end
    end
    return table.concat( lines, "\n" )
end

local function bySortName( a, b )
    if a.sortName ~= b.sortName then return a.sortName < b.sortName end
    return a.data.spawnname < b.data.spawnname
end

-- translate: category names the stock tab shows in the game's language.
local function readList( listName, contentType, translate )
    local groups = {}
    for class, entry in pairs( list.GetForEdit( listName ) ) do
        if istable( entry ) and ( listName ~= "Weapon" or entry.Spawnable ) then
            local category = entry.Category or entry.category
            category = phrase( translate[category] or category or OTHER )
            local name = entry.PrintName or entry.Name or class
            local material = entry.IconOverride or "entities/" .. class .. ".png"
            local group = groups[category]
            if not group then
                group = { name = category, depth = 0, items = {} }
                groups[category] = group
            end
            table.insert( group.items, {
                type = entry.ScriptedEntityType or contentType,
                name = phrase( name ),
                section = phrase( entry.SubCategory ),
                sortName = ( phrase( entry.SubCategory ) .. "\n" .. phrase( name ) ):lower(),
                material = material,
                admin = entry.AdminOnly,
                info = infoText( entry.Purpose, entry.Instructions, entry.Information ),
                author = isstring( entry.Author ) and entry.Author or nil,
                data = { nicename = tostring( name ), spawnname = tostring( class ), material = material, admin = entry.AdminOnly, weapon = entry.Weapons },
            } )
        end
    end

    local categories = {}
    for _, group in pairs( groups ) do
        table.sort( group.items, bySortName )
        table.insert( categories, group )
    end
    table.sort( categories, function( a, b ) return a.name:lower() < b.name:lower() end )
    return categories
end

local LISTS = { entity = "SpawnableEntities", weapon = "Weapon", npc = "NPC", vehicle = "Vehicles" }

local function spawnlistItem( object )
    if object.type == "model" then
        if not isstring( object.model ) or object.model == "" then return end
        return { type = "model", name = string.StripExtension( string.GetFileFromFilename( object.model ) ), model = object.model, data = object }
    end
    if not object.spawnname then return end
    local entry = LISTS[object.type] and list.GetEntry( LISTS[object.type], object.spawnname )
    return {
        type = object.type, name = phrase( object.nicename or object.spawnname ), material = object.material, admin = object.admin, data = object,
        info = entry and infoText( entry.Purpose, entry.Instructions, entry.Information ) or "",
    }
end

local function isMounted( spawnlist )
    return not spawnlist.needsapp or spawnlist.needsapp == "" or IsMounted( spawnlist.needsapp )
end

-- Adds the spawnlists under `parent`, each followed by its children. A parent without props is kept as a heading.
local function addSpawnlists( categories, spawnlists, parent, depth, showAll )
    for _, spawnlist in SortedPairs( spawnlists ) do
        if spawnlist.parentid == parent and ( showAll or isMounted( spawnlist ) ) then
            local category = { name = phrase( spawnlist.name ), depth = depth, items = {} }
            local section
            for _, object in SortedPairs( spawnlist.contents or {} ) do
                if object.type == "header" then
                    section = phrase( object.text )
                else
                    local item = spawnlistItem( object )
                    if item then
                        item.section = section
                        table.insert( category.items, item )
                    end
                end
            end
            local at = #categories + 1
            categories[at] = category
            if spawnlist.id ~= parent then addSpawnlists( categories, spawnlists, spawnlist.id, depth + 1, showAll ) end
            if #category.items == 0 and #categories == at then categories[at] = nil end
        end
    end
end

local function readProps()
    local categories = {}
    addSpawnlists( categories, spawnmenu.GetPropTable() or {}, 0, 0 )
    if #categories == 0 then addSpawnlists( categories, spawnmenu.GetPropTable() or {}, 0, 0, true ) end
    addSpawnlists( categories, spawnmenu.GetCustomPropTable() or {}, 0, 0 )
    return categories
end

-- Lists are read once and again when their size or table changes.
local function cached( read, getSource )
    local categories, lastSource, lastCount
    return function()
        local source, count = getSource()
        if not categories or source ~= lastSource or count ~= lastCount then
            categories, lastSource, lastCount = read(), source, count
        end
        return categories
    end
end

local function listTab( id, name, contentType, translate )
    local listName = LISTS[contentType]
    return {
        id = id, name = name,
        get = cached( function() return readList( listName, contentType, translate ) end, function()
            local source = list.GetForEdit( listName )
            return source, table.Count( source )
        end ),
    }
end

ConSuite.SpawnTabs = {
    { id = "props", name = "Props", get = cached( readProps, function()
        local source = spawnmenu.GetPropTable()
        return source, table.Count( source or {} ) + table.Count( spawnmenu.GetCustomPropTable() or {} )
    end ) },
    listTab( "entities", "Entities", "entity", {
        ["Editors"] = "#spawnmenu.category.editors", ["Fun + Games"] = "#spawnmenu.category.fun_games", ["Other"] = OTHER,
    } ),
    listTab( "weapons", "Weapons", "weapon", {} ),
    listTab( "npcs", "NPCs", "npc", {
        ["Animals"] = "#spawnmenu.category.animals", ["Combine"] = "#spawnmenu.category.combine",
        ["Humans + Resistance"] = "#spawnmenu.category.humans_resistance", ["Zombies + Enemy Aliens"] = "#spawnmenu.category.zombies_aliens",
        ["Other"] = OTHER,
    } ),
    listTab( "vehicles", "Vehicles", "vehicle", { ["Chairs"] = "#spawnmenu.category.chairs", ["Other"] = OTHER } ),
}

-- Clicks a stock icon that is never shown. Returns false when the content type made none.
function ConSuite.SpawnItem( item )
    local icon = spawnmenu.CreateContentIcon( item.type, nil, table.Copy( item.data ) )
    if not IsValid( icon ) then return false end
    icon:SetVisible( false )
    icon:DoClick()
    icon:Remove()
    return true
end
