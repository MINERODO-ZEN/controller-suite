-- Look and controls shared by the full screen menus.

local style = {}
ConSuite.Style = style

style.RADIUS = 8
style.DIM = Color( 0, 0, 0, 70 )
style.PANE = Color( 18, 21, 25, 190 )
style.TILE = Color( 40, 46, 54, 190 )
style.TILE_SELECTED = Color( 54, 72, 94 ) -- solid: outlines are a larger box behind it
style.ACCENT = Color( 43, 102, 168 )
style.ACCENT_WEAK = Color( 43, 102, 168, 110 )
style.OUTLINE = Color( 100, 170, 245 )
style.TEXT = Color( 240, 242, 245 )
style.TEXT_WEAK = Color( 178, 186, 197 )
style.BAR = Color( 255, 255, 255, 60 )
style.SCROLL = Color( 255, 255, 255, 130 )

local STICK_THRESHOLD = 0.5
local REPEAT_DELAY = 0.3
local REPEAT_SLOW, REPEAT_FAST, REPEAT_RAMP = 0.12, 0.035, 1.2 -- seconds between steps, and until they are fastest

local FONTS = { ConSuiteText = { 22, 500 }, ConSuiteSmall = { 18, 400 }, ConSuiteTitle = { 30, 600 } }

-- Sizes are given for a screen 1080 pixels high.
function style.px( value ) return math.Round( value * ScrH() / 1080 ) end

local shortened = {}

-- Call when a menu opens.
function style.Prepare()
    for name, font in pairs( FONTS ) do
        surface.CreateFont( name, { font = "Roboto", size = style.px( font[1] ), weight = font[2], extended = true } )
    end
    shortened = {}
end

function style.Fit( text, font, width )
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

function style.Approach( from, to )
    if not from or math.abs( from - to ) < 1 then return to end
    return Lerp( 1 - math.exp( -RealFrameTime() * 18 ), from, to )
end

-- The offset that keeps a row near the middle, with whole rows at the top except at the end of the list.
function style.ScrollTo( row, height, h, total )
    local wanted = math.Round( row + 0.5 - h / 2 / height ) * height
    return math.Clamp( wanted, 0, math.max( total - h, 0 ) )
end

-- Scrollbar in the gap to the right of `x`.
function style.ScrollBar( x, y, h, offset, total )
    if total <= h then return end
    local px = style.px
    local half = math.max( math.Round( px( 6 ) / 2 ), 2 )
    local length = math.Round( math.max( h * h / total, px( 30 ) ) )
    draw.RoundedBox( half, x + px( 8 ) - half, y + math.Round( ( h - length ) * offset / ( total - h ) ), half * 2, length, style.SCROLL )
end

local function padType()
    local pad = ConSuite.GetPad()
    return pad and pad.type or ""
end

-- Face button by position: bottom, left, right.
function style.Face( position, x, y )
    local kind = padType()
    surface.DrawCircle( x, y, style.px( 15 ), style.TEXT )
    if kind:sub( 1, 2 ) ~= "ps" then
        local letters = kind:sub( 1, 6 ) == "switch" and { bottom = "B", left = "Y", right = "A" } or { bottom = "A", left = "X", right = "B" }
        draw.SimpleText( letters[position], "ConSuiteSmall", x, y, style.TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
        return
    end
    local r = style.px( 6 )
    surface.SetDrawColor( style.TEXT )
    if position == "bottom" then
        surface.DrawLine( x - r, y - r, x + r, y + r )
        surface.DrawLine( x - r, y + r, x + r, y - r )
    elseif position == "left" then
        surface.DrawOutlinedRect( x - r, y - r, r * 2, r * 2, 1 )
    else
        surface.DrawCircle( x, y, r, style.TEXT )
    end
end

function style.ShoulderNames()
    if padType():sub( 1, 2 ) == "ps" then return "L1", "R1", "L2", "R2" end
    return "LB", "RB", "LT", "RT"
end

-- A key cap centred on y. Returns its width.
function style.Key( text, x, y )
    surface.SetFont( "ConSuiteSmall" )
    local w, h = surface.GetTextSize( text )
    w, h = w + style.px( 16 ), h + style.px( 6 )
    draw.RoundedBox( 5, x, y - h / 2, w, h, style.BAR )
    draw.SimpleText( text, "ConSuiteSmall", x + w / 2, y, style.TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
    return w
end

-- Tab bar. `onTab( index, x, y, w, h )` is called for each tab.
function style.Tabs( tabs, selected, left, right, onTab )
    local px = style.px
    local x, y, h = px( 48 ), px( 48 ), px( 56 )
    draw.RoundedBox( style.RADIUS, x, y, ScrW() - x * 2, h, style.PANE )
    x = x + px( 12 )
    x = x + style.Key( left, x, y + h / 2 ) + px( 12 )
    for i, entry in ipairs( tabs ) do
        surface.SetFont( "ConSuiteText" )
        local width = surface.GetTextSize( entry.name ) + px( 36 )
        if i == selected then draw.RoundedBox( 5, x, y + px( 8 ), width, h - px( 16 ), style.ACCENT ) end
        draw.SimpleText( entry.name, "ConSuiteText", x + width / 2, y + h / 2, i == selected and style.TEXT or style.TEXT_WEAK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
        if onTab then onTab( i, x, y, width, h ) end
        x = x + width + px( 4 )
    end
    style.Key( right, x + px( 8 ), y + h / 2 )
end

-- Bottom bar. hints: { { face = position or keys = { ... }, text = ... }, ... }. `status` is shown at the right end.
function style.Hints( hints, status )
    local px = style.px
    local h = px( 48 )
    local x, y = px( 48 ), ScrH() - px( 48 ) - h
    draw.RoundedBox( style.RADIUS, x, y, ScrW() - x * 2, h, style.PANE )
    x, y = x + px( 17 ), y + h / 2
    for _, hint in ipairs( hints ) do
        if hint.face then
            style.Face( hint.face, x + px( 15 ), y )
            x = x + px( 30 )
        else
            for i, key in ipairs( hint.keys ) do x = x + ( i > 1 and px( 6 ) or 0 ) + style.Key( key, x + ( i > 1 and px( 6 ) or 0 ), y ) end
        end
        x = x + px( 10 )
        x = x + draw.SimpleText( hint.text, "ConSuiteSmall", x, y, style.TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER ) + px( 25 )
    end
    if not status then return end
    local right = ScrW() - px( 48 ) - px( 17 )
    draw.SimpleText( style.Fit( status, "ConSuiteSmall", right - x ), "ConSuiteSmall", right, y, style.TEXT_WEAK, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER )
end

-- D-pad or left stick.
function style.Direction( state, buttons )
    local bits = ConSuite.ButtonBits
    for _, id in ipairs( { "up", "down", "left", "right" } ) do
        if bit.band( buttons, bits[id] ) ~= 0 then return id end
    end
    local x, y = state.lx, state.ly
    if math.max( math.abs( x ), math.abs( y ) ) < STICK_THRESHOLD then return end
    if math.abs( x ) > math.abs( y ) then return x > 0 and "right" or "left" end
    return y > 0 and "down" or "up"
end

local STEPS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- Returns a function to call every frame with the held direction. It calls step( dx, dy, repeated ), faster the longer it is held.
function style.Repeater( step )
    local held, since, repeatAt = nil, 0, 0
    return function( direction )
        local now = RealTime()
        if direction ~= held then
            held, since, repeatAt = direction, now, now + REPEAT_DELAY
            if direction then step( STEPS[direction][1], STEPS[direction][2], false ) end
        elseif direction and now >= repeatAt then
            repeatAt = now + Lerp( math.Clamp( ( now - since - REPEAT_DELAY ) / REPEAT_RAMP, 0, 1 ), REPEAT_SLOW, REPEAT_FAST )
            step( STEPS[direction][1], STEPS[direction][2], true )
        end
    end
end

-- The HUD would show through.
hook.Add( "HUDShouldDraw", "ConSuite.Menus", function()
    if ConSuite.SpawnMenuOpen() or ConSuite.SettingsOpen() then return false end
end )
