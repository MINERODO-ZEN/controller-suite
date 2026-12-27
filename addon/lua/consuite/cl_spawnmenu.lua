-- Full screen spawn menu for the controller. It shows no cursor and takes no mouse or keyboard input.
--
-- LB/RB tabs, LT/RT categories, D-pad or left stick moves the selection, right stick moves it fast.
-- A spawns and closes, X spawns and stays, B closes.

local STICK_THRESHOLD = 0.5
local REPEAT_DELAY = 0.3
local REPEAT_SLOW, REPEAT_FAST, REPEAT_RAMP = 0.12, 0.035, 1.2 -- seconds between steps, and until they are fastest
local FAST_ROWS = 22              -- rows per second at full right stick
local PREVIEW_DELAY = 0.15        -- seconds a selection rests before its model loads
local ICONS_PER_FRAME = 2
local FLASH_TIME = 0.25
local RADIUS = 8

local COLOR_DIM = Color( 0, 0, 0, 70 )
local COLOR_PANE = Color( 18, 21, 25, 190 )
local COLOR_TILE = Color( 40, 46, 54, 190 )
local COLOR_TILE_SELECTED = Color( 54, 72, 94 ) -- solid: the outline is a larger box behind it
local COLOR_ACCENT = Color( 43, 102, 168 )
local COLOR_ACCENT_WEAK = Color( 43, 102, 168, 110 )
local COLOR_OUTLINE = Color( 100, 170, 245 )
local COLOR_TEXT = Color( 240, 242, 245 )
local COLOR_TEXT_WEAK = Color( 178, 186, 197 )
local COLOR_BAR = Color( 255, 255, 255, 60 )
local COLOR_SCROLL = Color( 255, 255, 255, 130 )

local bits = ConSuite.ButtonBits
local root
local tab = 1
local memory = {}                 -- [tab id] = { category = name, items = { [category name] = index } }
local categories, category = {}, 1
local index = 1
local inCategories = false
local previous, ignored = 0, 0
local heldDirection, heldSince, repeatAt = nil, 0, 0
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
        draw.SimpleText( "?", "ConSuiteSpawnTitle", x + side / 2, y + side / 2, COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
    end
end

-- Text ------------------------------------------------------------------------------------------------------------

local shortened = {}              -- [font .. width .. text] = text that fits
local function fit( text, font, width )
    local key = font .. width .. text
    if shortened[key] then return shortened[key] end
    surface.SetFont( font )
    local result = text
    if surface.GetTextSize( text ) > width then
        local length = utf8.len( text ) or #text
        repeat
            length = length - 1
            result = utf8.sub( text, 1, length ) .. "..."
        until length <= 1 or surface.GetTextSize( result ) <= width
    end
    shortened[key] = result
    return result
end

local function layout()
    local w, h = ScrW(), ScrH()
    local function px( value ) return math.Round( value * h / 1080 ) end
    size.px = px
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

    for name, font in pairs( { ConSuiteSpawn = { 22, 500 }, ConSuiteSpawnSmall = { 18, 400 }, ConSuiteSpawnTitle = { 30, 600 } } ) do
        surface.CreateFont( name, { font = "Roboto", size = px( font[1] ), weight = font[2], extended = true } )
    end
    shortened = {}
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

local function approach( from, to )
    if not from or math.abs( from - to ) < 1 then return to end
    return Lerp( 1 - math.exp( -RealFrameTime() * 18 ), from, to )
end

-- The offset that keeps a row near the middle, with whole rows at the top except at the end of the list.
local function scrollTo( row, height, h, total )
    local wanted = math.Round( row + 0.5 - h / 2 / height ) * height
    return math.Clamp( wanted, 0, math.max( total - h, 0 ) )
end

-- Drawn in the gap to the right of `x`.
local function drawBar( x, h, offset, total )
    if total <= h then return end
    local half = math.max( math.Round( size.px( 6 ) / 2 ), 2 )
    local length = math.Round( math.max( h * h / total, size.px( 30 ) ) )
    draw.RoundedBox( half, x + math.Round( size.gap / 2 ) - half, math.Round( ( h - length ) * offset / ( total - h ) ), half * 2, length, COLOR_SCROLL )
end

local function buildCategories( parent )
    local panel = vgui.Create( "Panel", parent )
    panel:SetPos( size.margin, size.top )
    panel:SetSize( size.categories + size.gap, size.gridH )
    function panel:Paint( _, h )
        local w = size.categories
        draw.RoundedBox( RADIUS, 0, 0, w, h, COLOR_PANE )
        local row = size.categoryRow
        local total = #categories * row
        self.offset = approach( self.offset, scrollTo( category - 1, row, h, total ) )
        for i = math.max( 1, math.floor( self.offset / row ) + 1 ), math.min( #categories, math.ceil( ( self.offset + h ) / row ) ) do
            local entry, y = categories[i], math.Round( ( i - 1 ) * row - self.offset )
            if i == category then draw.RoundedBox( RADIUS, 0, y, w, row, inCategories and COLOR_ACCENT or COLOR_ACCENT_WEAK ) end
            local color = #entry.items > 0 and ( i == category and COLOR_TEXT or COLOR_TEXT_WEAK ) or COLOR_BAR
            local x = size.px( 16 ) + entry.depth * size.px( 16 )
            local count = #entry.items > 0 and tostring( #entry.items ) or ""
            draw.SimpleText( count, "ConSuiteSpawnSmall", w - size.px( 18 ), y + row / 2, COLOR_TEXT_WEAK, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER )
            draw.SimpleText( fit( entry.name, "ConSuiteSpawn", w - x - size.px( 72 ) ), "ConSuiteSpawn", x, y + row / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER )
        end
        drawBar( w, h, self.offset, total )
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
        self.offset, self.total = approach( self.offset, scrollTo( row, size.row, self:GetTall(), total ) ), total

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
                image:SetPos( x + ( size.tile - size.icon ) / 2, y + size.px( 6 ) )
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
                local edge = math.max( size.px( 4 ), 2 )
                draw.RoundedBox( RADIUS, x, y, size.tile, size.tile, inCategories and COLOR_TEXT_WEAK or COLOR_OUTLINE )
                draw.RoundedBox( RADIUS - 2, x + edge, y + edge, size.tile - edge * 2, size.tile - edge * 2, COLOR_TILE_SELECTED )
            else
                draw.RoundedBox( RADIUS, x, y, size.tile, size.tile, COLOR_TILE )
            end
            if not items[i].model then drawIcon( items[i], x + ( size.tile - size.icon ) / 2, y + size.px( 6 ), size.icon ) end
        end
        if #items == 0 then draw.SimpleText( "Empty", "ConSuiteSpawn", size.gridW / 2, h / 2, COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER ) end
    end

    function grid:PaintOver( _, h )
        if not self.offset then return end
        local items = currentItems()
        local first, last = range( self )
        for i = first, last do
            local x, y = position( self, i )
            local text = fit( items[i].name, "ConSuiteSpawnSmall", size.tile - size.px( 12 ) )
            draw.SimpleText( text, "ConSuiteSpawnSmall", x + size.tile / 2, y + size.tile - size.label / 2, i == index and COLOR_TEXT or COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
            if i == index then
                local flash = 1 - math.min( ( RealTime() - flashAt ) / FLASH_TIME, 1 )
                if flash > 0 then draw.RoundedBox( RADIUS, x, y, size.tile, size.tile, Color( 255, 255, 255, 110 * flash ) ) end
            end
        end
        drawBar( size.gridW, h, self.offset, self.total )
    end
    return grid
end

local function buildPreview( parent )
    local panel = vgui.Create( "Panel", parent )
    panel:SetPos( ScrW() - size.margin - size.preview, size.top )
    panel:SetSize( size.preview, size.gridH )
    local pad = size.px( 16 )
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
    local title, details = label( "ConSuiteSpawnTitle", COLOR_TEXT ), label( "ConSuiteSpawnSmall", COLOR_TEXT_WEAK )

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
        details:SetPos( pad, pad * 2 + side + title:GetTall() + size.px( 8 ) )
    end

    function panel:Paint( w, h )
        draw.RoundedBox( RADIUS, 0, 0, w, h, COLOR_PANE )
        if self.item and not self.item.model then drawIcon( self.item, pad, pad, side ) end
    end
    return panel
end

-- Button names by position: bottom, left, right.
local function drawFace( position, x, y )
    local pad = ConSuite.GetPad()
    local kind = pad and pad.type or ""
    local radius = size.px( 15 )
    surface.DrawCircle( x, y, radius, COLOR_TEXT )
    if kind:sub( 1, 2 ) ~= "ps" then
        local letters = kind:sub( 1, 6 ) == "switch" and { bottom = "B", left = "Y", right = "A" } or { bottom = "A", left = "X", right = "B" }
        draw.SimpleText( letters[position], "ConSuiteSpawnSmall", x, y, COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
        return
    end
    local r = size.px( 6 )
    surface.SetDrawColor( COLOR_TEXT )
    if position == "bottom" then
        surface.DrawLine( x - r, y - r, x + r, y + r )
        surface.DrawLine( x - r, y + r, x + r, y - r )
    elseif position == "left" then
        surface.DrawOutlinedRect( x - r, y - r, r * 2, r * 2, 1 )
    else
        surface.DrawCircle( x, y, r, COLOR_TEXT )
    end
end

local function shoulderNames()
    local pad = ConSuite.GetPad()
    if pad and pad.type and pad.type:sub( 1, 2 ) == "ps" then return "L1", "R1", "L2", "R2" end
    return "LB", "RB", "LT", "RT"
end

local function drawKey( text, x, y )
    surface.SetFont( "ConSuiteSpawnSmall" )
    local w, h = surface.GetTextSize( text )
    w, h = w + size.px( 16 ), h + size.px( 6 )
    draw.RoundedBox( 5, x, y - h / 2, w, h, COLOR_BAR )
    draw.SimpleText( text, "ConSuiteSpawnSmall", x + w / 2, y, COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
    return w
end

local function paintRoot( _, w, h )
    loadsLeft = ICONS_PER_FRAME
    surface.SetDrawColor( COLOR_DIM )
    surface.DrawRect( 0, 0, w, h )

    local px = size.px
    local lb, rb, lt, rt = shoulderNames()
    local x, y, bar = size.margin, size.margin, px( 56 )
    draw.RoundedBox( RADIUS, x, y, w - x * 2, bar, COLOR_PANE )
    x = x + px( 12 )
    x = x + drawKey( lb, x, y + bar / 2 ) + px( 12 )
    for i, entry in ipairs( ConSuite.SpawnTabs ) do
        surface.SetFont( "ConSuiteSpawn" )
        local width = surface.GetTextSize( entry.name ) + px( 36 )
        if i == tab then draw.RoundedBox( 5, x, y + px( 8 ), width, bar - px( 16 ), COLOR_ACCENT ) end
        draw.SimpleText( entry.name, "ConSuiteSpawn", x + width / 2, y + bar / 2, i == tab and COLOR_TEXT or COLOR_TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
        x = x + width + px( 4 )
    end
    drawKey( rb, x + px( 8 ), y + bar / 2 )

    y = h - size.margin - px( 48 )
    draw.RoundedBox( RADIUS, size.margin, y, w - size.margin * 2, px( 48 ), COLOR_PANE )
    x, y = size.margin + px( 32 ), y + px( 24 )
    local function hint( width, text )
        x = x + width + px( 10 )
        x = x + draw.SimpleText( text, "ConSuiteSpawnSmall", x, y, COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER ) + px( 40 )
    end
    for _, entry in ipairs( { { "bottom", inCategories and "Select" or "Spawn and close" }, { "left", "Spawn" }, { "right", "Close" } } ) do
        drawFace( entry[1], x, y )
        hint( px( 15 ), entry[2] )
    end
    local width = drawKey( lt, x, y )
    width = width + px( 6 ) + drawKey( rt, x + width + px( 6 ), y )
    hint( width, "Category" )
end

-- The HUD would show through.
hook.Add( "HUDShouldDraw", "ConSuite.SpawnMenu", function()
    if IsValid( root ) then return false end
end )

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
    inCategories, heldDirection, fast = false, nil, 0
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

local function readDirection( state, buttons )
    if bit.band( buttons, bits.up ) ~= 0 then return "up" end
    if bit.band( buttons, bits.down ) ~= 0 then return "down" end
    if bit.band( buttons, bits.left ) ~= 0 then return "left" end
    if bit.band( buttons, bits.right ) ~= 0 then return "right" end
    local x, y = state.lx, state.ly
    if math.max( math.abs( x ), math.abs( y ) ) < STICK_THRESHOLD then return end
    if math.abs( x ) > math.abs( y ) then return x > 0 and "right" or "left" end
    return y > 0 and "down" or "up"
end

local STEPS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function updateDirection( direction )
    local now = RealTime()
    if direction ~= heldDirection then
        heldDirection, heldSince, repeatAt = direction, now, now + REPEAT_DELAY
        if direction then moveBy( STEPS[direction][1], STEPS[direction][2] ) end
    elseif direction and now >= repeatAt then
        repeatAt = now + Lerp( math.Clamp( ( now - heldSince - REPEAT_DELAY ) / REPEAT_RAMP, 0, 1 ), REPEAT_SLOW, REPEAT_FAST )
        -- Holding left stops at the first column; entering the categories takes a new press.
        if direction == "left" and not inCategories and ( index - 1 ) % size.columns == 0 then return end
        moveBy( STEPS[direction][1], STEPS[direction][2] )
    end
end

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
    updateDirection( readDirection( state, buttons ) )
    updateFast( state )
end
