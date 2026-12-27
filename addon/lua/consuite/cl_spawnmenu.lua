-- Full screen spawn menu for the controller. It shows no cursor and takes no mouse or keyboard input.
--
-- LB/RB tabs, LT/RT categories, D-pad or left stick moves the selection, right stick moves it fast.
-- A spawns and closes, X spawns and stays, B closes.

local FAST_ROWS = 22              -- rows per second at full right stick
local PREVIEW_DELAY = 0.15        -- seconds a selection rests before its model loads
local ICONS_PER_FRAME = 2
local FLASH_TIME = 0.25

local style = ConSuite.Style
local px = style.px
local RADIUS = style.RADIUS
local COLOR_PANE, COLOR_TILE, COLOR_TILE_SELECTED = style.PANE, style.TILE, style.TILE_SELECTED
local COLOR_ACCENT, COLOR_ACCENT_WEAK, COLOR_OUTLINE = style.ACCENT, style.ACCENT_WEAK, style.OUTLINE
local COLOR_TEXT, COLOR_TEXT_WEAK, COLOR_BAR = style.TEXT, style.TEXT_WEAK, style.BAR

local bits = ConSuite.ButtonBits
local root
local tab = 1
local memory = {}                 -- [tab id] = { category = name, items = { [category name] = index } }
local categories, category = {}, 1
local index = 1
local inCategories = false
local previous, ignored = 0, 0
local fast = 0
local selectedAt = 0
local flashAt = 0
local size = {}                   -- layout, in pixels

function ConSuite.SpawnMenuOpen() return IsValid( root ) end

local function currentItems() return categories[category] and categories[category].items or {} end
local function currentItem() return currentItems()[index] end

-- Icons -----------------------------------------------------------------------------------------------------------

local materials = {}              -- [path] = material, or false when there is none
local loadsLeft = 0

local function getMaterial( path )
    if not path then return false end
    if materials[path] ~= nil then return materials[path] end
    if loadsLeft <= 0 then return end
    loadsLeft = loadsLeft - 1
    local material = Material( path, "smooth" )
    -- Older addons keep their icons as VMT files.
    if material:IsError() then material = Material( ( path:gsub( "entities/", "VGUI/entities/" ):gsub( "%.png$", "" ) ) ) end
    materials[path] = not material:IsError() and material
    return materials[path]
end

local function drawIcon( item, x, y, side )
    local material = getMaterial( item.material )
    if material then
        surface.SetMaterial( material )
        surface.SetDrawColor( 255, 255, 255 )
        surface.DrawTexturedRect( x, y, side, side )
    elseif material == false then
        draw.SimpleText( "?", "ConSuiteTitle", x + side / 2, y + side / 2, COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
    end
end

-- Layout ---------------------------------------------------------------------------------------------------------

local function layout()
    local w, h = ScrW(), ScrH()
    size.margin = px( 48 )
    size.gap = px( 16 )
    size.top = size.margin + px( 56 ) + size.gap
    size.bottom = h - size.margin - px( 48 ) - size.gap
    size.categories = px( 320 )
    size.preview = px( 360 )
    size.gridX = size.margin + size.categories + size.gap
    size.gridW = w - size.gridX - size.gap - size.preview - size.margin
    size.gridH = size.bottom - size.top
    size.columns = math.max( 2, math.floor( ( size.gridW + px( 10 ) ) / px( 180 ) ) )
    size.space = px( 10 )
    size.tile = math.floor( ( size.gridW - size.space * ( size.columns - 1 ) ) / size.columns )
    size.label = px( 34 )
    size.icon = size.tile - size.label - px( 8 )
    size.row = size.tile + size.space
    size.categoryRow = px( 44 )
    style.Prepare()
end

-- Selection -------------------------------------------------------------------------------------------------------

local function remember()
    local id = ConSuite.SpawnTabs[tab].id
    memory[id] = memory[id] or { items = {} }
    local current = categories[category]
    if not current then return end
    memory[id].category = current.name
    memory[id].items[current.name] = index
end

local function setIndex( value )
    index = math.Clamp( value, 1, math.max( #currentItems(), 1 ) )
    selectedAt = RealTime()
end

local function setCategory( value, jump )
    remember()
    category = value
    local current = categories[category]
    local known = memory[ConSuite.SpawnTabs[tab].id]
    setIndex( current and known and known.items[current.name] or 1 )
    if IsValid( root ) then root.grid:Reset() end
    if jump and IsValid( root ) then root.categories.offset = nil end
end

local function setTab( value )
    if categories[category] then remember() end
    tab = value
    categories = ConSuite.SpawnTabs[tab].get()
    local known = memory[ConSuite.SpawnTabs[tab].id]
    category = 0
    local target
    for i, entry in ipairs( categories ) do
        if #entry.items > 0 and not target or known and entry.name == known.category then target = i end
    end
    setCategory( target or 1, true )
end

-- Headings without items are skipped.
local function stepCategory( direction, wrap )
    local at = category
    for _ = 1, #categories do
        at = at + direction
        if at < 1 or at > #categories then
            if not wrap then return end
            at = at < 1 and #categories or 1
        end
        if #categories[at].items > 0 then setCategory( at ) return end
    end
end

local function moveBy( dx, dy )
    if inCategories then
        if dy ~= 0 then stepCategory( dy ) end
        if dx > 0 and #currentItems() > 0 then inCategories = false end
        return
    end
    local column = ( index - 1 ) % size.columns
    if dx < 0 and column == 0 then
        inCategories = true
    elseif dx ~= 0 then
        if column + dx < size.columns and index + dx <= #currentItems() then setIndex( index + dx ) end
    elseif dy < 0 then
        if index > size.columns then setIndex( index - size.columns ) end
    else
        -- The last row may be short; going down then ends on its last tile.
        local rows = math.ceil( #currentItems() / size.columns )
        if math.ceil( index / size.columns ) < rows then setIndex( index + size.columns ) end
    end
end

-- Panels ----------------------------------------------------------------------------------------------------------

local function buildCategories( parent )
    local panel = vgui.Create( "Panel", parent )
    panel:SetPos( size.margin, size.top )
    panel:SetSize( size.categories + size.gap, size.gridH )
    function panel:Paint( _, h )
        local w = size.categories
        draw.RoundedBox( RADIUS, 0, 0, w, h, COLOR_PANE )
        local row = size.categoryRow
        local total = #categories * row
        self.offset = style.Approach( self.offset, style.ScrollTo( category - 1, row, h, total ) )
        for i = math.max( 1, math.floor( self.offset / row ) + 1 ), math.min( #categories, math.ceil( ( self.offset + h ) / row ) ) do
            local entry, y = categories[i], math.Round( ( i - 1 ) * row - self.offset )
            if i == category then draw.RoundedBox( RADIUS, 0, y, w, row, inCategories and COLOR_ACCENT or COLOR_ACCENT_WEAK ) end
            local color = #entry.items > 0 and ( i == category and COLOR_TEXT or COLOR_TEXT_WEAK ) or COLOR_BAR
            local x = px( 16 ) + entry.depth * px( 16 )
            local count = #entry.items > 0 and tostring( #entry.items ) or ""
            draw.SimpleText( count, "ConSuiteSmall", w - px( 18 ), y + row / 2, COLOR_TEXT_WEAK, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER )
            draw.SimpleText( style.Fit( entry.name, "ConSuiteText", w - x - px( 72 ) ), "ConSuiteText", x, y + row / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER )
        end
        style.ScrollBar( w, 0, h, self.offset, total )
    end
    return panel
end

-- Only the tiles in view exist. Model icons are panels, taken from a pool; everything else is drawn.
local function buildGrid( parent )
    local grid = vgui.Create( "Panel", parent )
    grid:SetPos( size.gridX, size.top )
    grid:SetSize( size.gridW + size.gap, size.gridH )
    grid.used, grid.free = {}, {}

    function grid:Reset()
        self.offset = nil
        for i, image in pairs( self.used ) do
            image:SetVisible( false )
            table.insert( self.free, image )
            self.used[i] = nil
        end
    end

    local function range( self )
        local first = math.max( math.floor( self.offset / size.row ), 0 ) * size.columns + 1
        local last = math.min( math.ceil( ( self.offset + self:GetTall() ) / size.row ) * size.columns, #currentItems() )
        return first, last
    end
    local function position( self, i )
        return ( ( i - 1 ) % size.columns ) * ( size.tile + size.space ), math.floor( math.floor( ( i - 1 ) / size.columns ) * size.row - self.offset )
    end

    function grid:Think()
        local items = currentItems()
        local total = math.ceil( #items / size.columns ) * size.row - size.space
        local row = math.floor( ( index - 1 ) / size.columns )
        self.offset, self.total = style.Approach( self.offset, style.ScrollTo( row, size.row, self:GetTall(), total ) ), total

        local first, last = range( self )
        for i, image in pairs( self.used ) do
            if i < first or i > last then
                image:SetVisible( false )
                table.insert( self.free, image )
                self.used[i] = nil
            end
        end
        for i = first, last do
            local item = items[i]
            if item.model then
                local image = self.used[i]
                if not image then
                    image = table.remove( self.free ) or vgui.Create( "ModelImage", self )
                    image:SetMouseInputEnabled( false )
                    image:SetSize( size.icon, size.icon )
                    local body = string.Trim( tostring( item.data.body or "" ), "B" )
                    image:SetModel( item.model, tonumber( item.data.skin ) or 0, #body == 9 and body or "000000000" )
                    image:SetVisible( true )
                    self.used[i] = image
                end
                local x, y = position( self, i )
                image:SetPos( x + ( size.tile - size.icon ) / 2, y + px( 6 ) )
            end
        end
    end

    function grid:Paint( _, h )
        if not self.offset then return end
        local items = currentItems()
        local first, last = range( self )
        for i = first, last do
            local x, y = position( self, i )
            if i == index then
                local edge = math.max( px( 4 ), 2 )
                draw.RoundedBox( RADIUS, x, y, size.tile, size.tile, inCategories and COLOR_TEXT_WEAK or COLOR_OUTLINE )
                draw.RoundedBox( RADIUS - 2, x + edge, y + edge, size.tile - edge * 2, size.tile - edge * 2, COLOR_TILE_SELECTED )
            else
                draw.RoundedBox( RADIUS, x, y, size.tile, size.tile, COLOR_TILE )
            end
            if not items[i].model then drawIcon( items[i], x + ( size.tile - size.icon ) / 2, y + px( 6 ), size.icon ) end
        end
        if #items == 0 then draw.SimpleText( "Empty", "ConSuiteText", size.gridW / 2, h / 2, COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER ) end
    end

    function grid:PaintOver( _, h )
        if not self.offset then return end
        local items = currentItems()
        local first, last = range( self )
        for i = first, last do
            local x, y = position( self, i )
            local text = style.Fit( items[i].name, "ConSuiteSmall", size.tile - px( 12 ) )
            draw.SimpleText( text, "ConSuiteSmall", x + size.tile / 2, y + size.tile - size.label / 2, i == index and COLOR_TEXT or COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
            if i == index then
                local flash = 1 - math.min( ( RealTime() - flashAt ) / FLASH_TIME, 1 )
                if flash > 0 then draw.RoundedBox( RADIUS, x, y, size.tile, size.tile, Color( 255, 255, 255, 110 * flash ) ) end
            end
        end
        style.ScrollBar( size.gridW, 0, h, self.offset, self.total )
    end
    return grid
end

local function buildPreview( parent )
    local panel = vgui.Create( "Panel", parent )
    panel:SetPos( ScrW() - size.margin - size.preview, size.top )
    panel:SetSize( size.preview, size.gridH )
    local pad = px( 16 )
    local side = size.preview - pad * 2

    local model = vgui.Create( "DModelPanel", panel )
    model:SetPos( pad, pad )
    model:SetSize( side, side )
    model:SetMouseInputEnabled( false )
    model:SetVisible( false )
    function model:LayoutEntity( entity ) entity:SetAngles( Angle( 0, RealTime() * 30 % 360, 0 ) ) end

    local function label( font, color )
        local text = vgui.Create( "DLabel", panel )
        text:SetFont( font )
        text:SetTextColor( color )
        text:SetWrap( true )
        text:SetAutoStretchVertical( true )
        text:SetWide( side )
        return text
    end
    local title, details = label( "ConSuiteTitle", COLOR_TEXT ), label( "ConSuiteSmall", COLOR_TEXT_WEAK )

    local function showModel( item )
        model:SetModel( item.model )
        local entity = model:GetEntity()
        if not IsValid( entity ) then return end
        entity:SetSkin( tonumber( item.data.skin ) or 0 )
        local low, high = entity:GetRenderBounds()
        local radius = math.max( low:Distance( high ) / 2, 1 )
        local middle = ( low + high ) / 2
        -- The model turns around its origin, so the view has to hold the circle its middle moves on.
        radius = radius + math.sqrt( middle.x ^ 2 + middle.y ^ 2 )
        local center = Vector( 0, 0, middle.z )
        model:SetFOV( 40 )
        model:SetLookAt( center )
        model:SetCamPos( center + Vector( 1, 0, 0.35 ):GetNormalized() * radius / math.sin( math.rad( 20 ) ) )
        model.FarZ = 4096 + radius * 8
        model:SetVisible( true )
    end

    function panel:Think()
        local item = currentItem()
        if item ~= self.item then
            self.item, self.loaded = item, false
            model:SetVisible( false )
            title:SetText( item and item.name or "" )
            local lines = {}
            if item then
                if item.admin then table.insert( lines, "Admin only" ) end
                if item.author and item.author ~= "" then table.insert( lines, "By " .. item.author ) end
                if item.info and item.info ~= "" then table.insert( lines, "\n" .. item.info ) end
            end
            details:SetText( table.concat( lines, "\n" ) )
        end
        if item and item.model and not self.loaded and RealTime() - selectedAt >= PREVIEW_DELAY then
            self.loaded = true
            showModel( item )
        end
        title:SetPos( pad, pad * 2 + side )
        details:SetPos( pad, pad * 2 + side + title:GetTall() + px( 8 ) )
    end

    function panel:Paint( w, h )
        draw.RoundedBox( RADIUS, 0, 0, w, h, COLOR_PANE )
        if self.item and not self.item.model then drawIcon( self.item, pad, pad, side ) end
    end
    return panel
end

local function paintRoot( _, w, h )
    loadsLeft = ICONS_PER_FRAME
    surface.SetDrawColor( style.DIM )
    surface.DrawRect( 0, 0, w, h )

    local lb, rb, lt, rt = style.ShoulderNames()
    style.Tabs( ConSuite.SpawnTabs, tab, lb, rb )
    style.Hints( {
        { face = "bottom", text = inCategories and "Select" or "Spawn and close" },
        { face = "left", text = "Spawn" },
        { face = "right", text = "Close" },
        { keys = { lt, rt }, text = "Category" },
    } )
end

-- Opening and controls --------------------------------------------------------------------------------------------

function ConSuite.CloseSpawnMenu()
    if not IsValid( root ) then return end
    remember()
    root:Remove()
end

-- Returns false when the gamemode has no spawn menu to stand in for.
function ConSuite.OpenSpawnMenu()
    if IsValid( root ) then return true end
    if not IsValid( g_SpawnMenu ) or not spawnmenu.GetPropTable then return false end
    if hook.Run( "SpawnMenuOpen" ) == false then return true end
    if g_SpawnMenu:IsVisible() then g_SpawnMenu:Close() end
    if IsValid( g_ContextMenu ) and g_ContextMenu:IsVisible() then g_ContextMenu:Close() end

    layout()
    inCategories, fast = false, 0
    previous, ignored = 0, ConSuite.Update().buttons -- buttons already down count after release
    root = vgui.Create( "Panel" )
    root:SetSize( ScrW(), ScrH() )
    root:SetMouseInputEnabled( false )
    root:SetKeyboardInputEnabled( false )
    root.Paint = paintRoot
    root.categories = buildCategories( root )
    root.grid = buildGrid( root )
    buildPreview( root )
    categories, category = {}, 1
    setTab( tab )
    return true
end

local function spawn( stay )
    local item = currentItem()
    if not item then return end
    if ConSuite.SpawnItem( item ) then flashAt = RealTime() end
    if not stay then ConSuite.CloseSpawnMenu() end
end

local updateDirection = style.Repeater( function( dx, dy, repeated )
    -- Holding left stops at the first column; entering the categories takes a new press.
    if repeated and dx < 0 and not inCategories and ( index - 1 ) % size.columns == 0 then return end
    moveBy( dx, dy )
end )

local function updateFast( state )
    local _, y = ConSuite.ShapeStick( state.rx, state.ry, ConSuite.cvars.deadzone_right:GetFloat(), 1.5 )
    if y == 0 then
        fast = 0
        return
    end
    fast = fast + y * FAST_ROWS * math.min( RealFrameTime(), 0.1 )
    while math.abs( fast ) >= 1 do
        local step = fast > 0 and 1 or -1
        fast = fast - step
        moveBy( 0, step )
    end
end

-- Called once per frame.
function ConSuite.UpdateSpawnMenu( state )
    if not IsValid( root ) then return end
    if not ConSuite.GetPad() or not ConSuite.cvars.enabled:GetBool() then ConSuite.CloseSpawnMenu() return end
    if root:GetWide() ~= ScrW() or root:GetTall() ~= ScrH() then ConSuite.CloseSpawnMenu() return end
    -- The pause menu goes first.
    if gui.IsGameUIVisible() then
        ignored = state.buttons
        return
    end

    ignored = bit.band( ignored, state.buttons )
    local buttons = bit.band( state.buttons, bit.bnot( ignored ) )
    local pressed = bit.band( buttons, bit.bnot( previous ) )
    previous = buttons
    local function hit( id ) return bit.band( pressed, bits[id] ) ~= 0 end

    if hit( "b" ) then ConSuite.CloseSpawnMenu() return end
    if hit( "lb" ) or hit( "rb" ) then setTab( ( tab - 1 + ( hit( "rb" ) and 1 or -1 ) ) % #ConSuite.SpawnTabs + 1 ) end
    if hit( "lt" ) then stepCategory( -1, true ) elseif hit( "rt" ) then stepCategory( 1, true ) end
    if hit( "a" ) then
        if inCategories then inCategories = #currentItems() == 0 else spawn( false ) return end
    elseif hit( "x" ) then
        spawn( true )
    end
    for _, id in ipairs( { "y", "back", "start", "ls", "rs", "touch_left", "touch_right" } ) do
        if hit( id ) and GetConVar( "consuite_tap_" .. id ):GetString() == "spawnmenu" then ConSuite.CloseSpawnMenu() return end
    end
    updateDirection( style.Direction( state, buttons ) )
    updateFast( state )
end
