-- Mouse control for any menu that shows a cursor.
--
-- Right stick or one finger on the touchpad moves the cursor. Two fingers and the left stick scroll.
-- The D-pad jumps between clickable panels, or nudges the cursor while a click is held, for sliders.
-- Left click: A, RT, touchpad left press. Right click: X, LT, touchpad right press. B closes. LB/RB switch spawn menu tabs.

local INJECT_SEND_INPUT = 2       -- updates input.IsMouseDown, which dragging and sliders need
local STICK_SPEED = 1.2           -- screen heights per second at full stick
local STICK_CURVE = 2
local TOUCH_ASPECT = 0.5          -- touchpad height / width
local CLICK_SLIP = 0.03           -- finger travel ignored after a press, so that a click does not move the cursor
local SCROLL_SPEED = 14           -- wheel steps per second at full stick
local TOUCH_SCROLL_STEP = 0.05    -- finger travel per wheel step
local REPEAT_DELAY, REPEAT_INTERVAL = 0.35, 0.12
local NUDGE_SPEED = 0.15          -- screen heights per second
local MAX_STEP = 0.1

local bits = ConSuite.ButtonBits
local LEFT_CLICK = bit.bor( bits.a, bits.rt, bits.touch_left )
local RIGHT_CLICK = bit.bor( bits.x, bits.lt, bits.touch_right )
local TOUCH_CLICK = bit.bor( bits.touch_left, bits.touch_right )

local DPAD = bit.bor( bits.up, bits.down, bits.left, bits.right )

local active = false
local previous, ignored = 0, 0
local mouseDown = {}
local x, y = 0, 0
local lastTime = 0
local scroll = 0
local slip = 0
local repeatAt = 0

local function setMouse( code, down )
    if ( mouseDown[code] or false ) == down then return end
    if consuite.InjectButton( code, down, INJECT_SEND_INPUT ) or not down then mouseDown[code] = down end
end

local function releaseMouse()
    for code in pairs( mouseDown ) do setMouse( code, false ) end
end

local function isOpen( panel ) return IsValid( panel ) and panel:IsVisible() end

local function closeMenu()
    if gui.IsGameUIVisible() then gui.HideGameUI() return end
    if ConSuite.IsDropdownOpen() then CloseDermaMenus() return end
    if isOpen( g_SpawnMenu ) then ConSuite.Actions.spawnmenu_stock.run() return end
    if isOpen( g_ContextMenu ) then ConSuite.Actions.contextmenu.run() return end

    if ConSuite.CloseMwbList() then return end

    -- Other menus: the window under the cursor, if it has a close button. Weapon menus may be windows without one.
    local panel = vgui.GetHoveredPanel()
    while IsValid( panel ) do
        if panel.Close and IsValid( panel.btnClose ) and panel.btnClose:IsVisible() then panel:Close() return end
        panel = panel:GetParent()
    end
    ConSuite.CloseCustomization()
end
ConSuite.CloseMenu = closeMenu

local function switchTab( direction )
    if not isOpen( g_SpawnMenu ) then return end
    local sheet = g_SpawnMenu:GetCreationMenu()
    local items = sheet:GetItems()
    for i, item in ipairs( items ) do
        if item.Tab == sheet:GetActiveTab() then
            sheet:SetActiveTab( items[( i - 1 + direction ) % #items + 1].Tab )
            return
        end
    end
end

-- input.SetCursorPos and gui.InternalMouseWheeled do nothing in the pause menu.
local function cursorPos() return consuite.GetCursor( ScrW(), ScrH() ) end

local function mouseWheel( steps )
    if gui.IsGameUIVisible() then consuite.InjectWheel( steps ) else gui.InternalMouseWheeled( steps ) end
end

local function moveCursor( dx, dy )
    if dx == 0 and dy == 0 then return end
    ConSuite.StopFollowing()
    local cx, cy = cursorPos()
    if not cx then return end
    -- Fractions are kept unless something else moved the cursor.
    if math.abs( cx - x ) > 2 or math.abs( cy - y ) > 2 then x, y = cx, cy end
    x = math.Clamp( x + dx, 0, ScrW() - 1 )
    y = math.Clamp( y + dy, 0, ScrH() - 1 )
    consuite.SetCursor( ScrW(), ScrH(), math.Round( x ), math.Round( y ) )
end

local function addScroll( steps )
    scroll = scroll + steps
    local whole = scroll > 0 and math.floor( scroll ) or math.ceil( scroll )
    if whole == 0 then return end
    scroll = scroll - whole
    mouseWheel( whole )
end

local function updateTouch( pad, buttons )
    if pad.touchpads == 0 then return end
    local a, b = pad.fingers[1], pad.fingers[2]
    local clicking = bit.band( buttons, TOUCH_CLICK ) ~= 0
    if not clicking then slip = 0 end

    if a.down and b.down and not clicking then
        addScroll( ( a.dy + b.dy ) / 2 / TOUCH_SCROLL_STEP )
        return
    end

    -- While pressed, either finger can drag.
    local dx = ( a.down and a.dx or 0 ) + ( b.down and b.dx or 0 )
    local dy = ( a.down and a.dy or 0 ) + ( b.down and b.dy or 0 )
    if clicking and slip < CLICK_SLIP then
        slip = slip + math.sqrt( dx * dx + dy * dy )
        return
    end
    local scale = ScrW() * ConSuite.cvars.touch_speed:GetFloat()
    moveCursor( dx * scale, dy * scale * TOUCH_ASPECT )
end

local function updateSticks( state, dt )
    local rx, ry = ConSuite.ShapeStick( state.rx, state.ry, ConSuite.cvars.deadzone_right:GetFloat(), STICK_CURVE )
    local scale = ScrH() * STICK_SPEED * ConSuite.cvars.cursor_speed:GetFloat() * dt
    moveCursor( rx * scale, ry * scale )

    if ConSuite.CanMoveInMenu() then return end
    local _, ly = ConSuite.ShapeStick( state.lx, state.ly, ConSuite.cvars.deadzone_left:GetFloat(), 1 )
    if ly ~= 0 then addScroll( -ly * SCROLL_SPEED * dt ) end
end

local DIRECTIONS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function updateDpad( buttons, dt )
    local id
    for name in pairs( DIRECTIONS ) do
        if bit.band( buttons, bits[name] ) ~= 0 then id = name end
    end
    if id then
        local dx, dy = DIRECTIONS[id][1], DIRECTIONS[id][2]
        local pressed = bit.band( previous, bits[id] ) == 0
        if mouseDown[MOUSE_LEFT] then
            local step = ScrH() * NUDGE_SPEED * dt
            moveCursor( dx * step, dy * step )
        elseif pressed or RealTime() >= repeatAt then
            repeatAt = RealTime() + ( pressed and REPEAT_DELAY or REPEAT_INTERVAL )
            if gui.IsGameUIVisible() then
                if dy ~= 0 then mouseWheel( -dy ) end -- the pause menu's panels are out of reach
            else
                local cx, cy = cursorPos()
                if cx then ConSuite.Navigate( cx, cy, dx, dy ) end
            end
        end
    end

    local tx, ty = ConSuite.FollowTarget()
    if tx and not mouseDown[MOUSE_LEFT] then
        x, y = tx, ty
        consuite.SetCursor( ScrW(), ScrH(), math.Round( x ), math.Round( y ) )
    end
end

local function updateButtons( buttons )
    local pressed = bit.band( buttons, bit.bnot( previous ) )
    local function hit( id ) return bit.band( pressed, bits[id] ) ~= 0 end

    setMouse( MOUSE_LEFT, bit.band( buttons, LEFT_CLICK ) ~= 0 )
    setMouse( MOUSE_RIGHT, bit.band( buttons, RIGHT_CLICK ) ~= 0 )

    if hit( "b" ) then closeMenu() return end
    if hit( "lb" ) then switchTab( -1 ) end
    if hit( "rb" ) then switchTab( 1 ) end

    -- Menu buttons other than the D-pad also work inside menus: they close their own menu or switch to theirs.
    for _, button in ipairs( ConSuite.Buttons ) do
        local action = ConSuite.Actions[button.tap:GetString()]
        if action and action.menu and hit( button.id ) and bit.band( bits[button.id], bit.bor( LEFT_CLICK, RIGHT_CLICK, DPAD ) ) == 0 then
            action.run()
            return
        end
    end
end

-- The context menu leaves movement to the player, as it does with a keyboard.
function ConSuite.CanMoveInMenu()
    return isOpen( g_ContextMenu ) and not gui.IsGameUIVisible() and not IsValid( vgui.GetKeyboardFocus() )
end

-- Called once per frame.
function ConSuite.UpdateCursor( state, inMenu )
    local now = SysTime()
    local dt = math.min( now - lastTime, MAX_STEP )
    lastTime = now

    local pad = ConSuite.GetPad()
    -- The settings menu reads the pad itself.
    if not inMenu or not pad or ConSuite.SettingsOpen() and not gui.IsGameUIVisible() then
        if active then releaseMouse() end
        active = false
        return
    end
    if not active then
        active = true
        ignored = state.buttons -- buttons already down when the menu opened
        previous, scroll = 0, 0
    end
    if not vgui.CursorVisible() and not gui.IsGameUIVisible() then releaseMouse() return end

    ignored = bit.band( ignored, state.buttons )
    local buttons = bit.band( state.buttons, bit.bnot( ignored ) )
    if ConSuite.UpdateMwbMenu( state, buttons, bit.band( buttons, bit.bnot( previous ) ) ) then
        releaseMouse()
        previous = buttons
        return
    end
    updateSticks( state, dt )
    updateTouch( pad, buttons )
    updateButtons( buttons )
    updateDpad( buttons, dt )
    previous = buttons
end

hook.Add( "ShutDown", "ConSuite.ReleaseMouse", releaseMouse )
