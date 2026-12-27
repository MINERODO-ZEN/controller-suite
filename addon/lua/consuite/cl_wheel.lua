-- Weapon wheel: one sector per weapon slot. The right stick picks the slot, RB steps through its weapons,
-- B cancels, releasing the wheel button selects.

local STICK_THRESHOLD = 0.5
local COLOR_SECTOR = Color( 20, 20, 20, 200 )
local COLOR_SELECTED = Color( 70, 110, 160, 230 )
local COLOR_TEXT = Color( 255, 255, 255 )
local COLOR_COUNT = Color( 180, 180, 180 )

local open = false
local slots = {}      -- { { weapons = { ... }, index = n, polys = { ... }, x, y }, ... }
local selected
local remembered = {} -- [slot number] = weapon last picked there

surface.CreateFont( "ConSuiteWheel", { font = "Roboto", size = math.max( 14, ScreenScale( 6 ) ), weight = 500 } )

function ConSuite.WheelOpen() return open end

local function currentWeapon( slot )
    local weapon = slot.weapons[slot.index]
    return IsValid( weapon ) and weapon or nil
end

-- Angles run clockwise from the top.
local function buildShape( slot, i, count )
    local cx, cy = ScrW() / 2, ScrH() / 2
    local outer, inner = ScrH() * 0.34, ScrH() * 0.15
    local width = math.pi * 2 / count
    local gap = count > 1 and 0.015 or 0
    local from, to = ( i - 1.5 ) * width + gap, ( i - 0.5 ) * width - gap
    local steps = math.max( 2, math.ceil( 48 / count ) )

    slot.polys = {}
    for step = 0, steps - 1 do
        local a, b = Lerp( step / steps, from, to ), Lerp( ( step + 1 ) / steps, from, to )
        slot.polys[step + 1] = {
            { x = cx + math.sin( a ) * outer, y = cy - math.cos( a ) * outer },
            { x = cx + math.sin( b ) * outer, y = cy - math.cos( b ) * outer },
            { x = cx + math.sin( b ) * inner, y = cy - math.cos( b ) * inner },
            { x = cx + math.sin( a ) * inner, y = cy - math.cos( a ) * inner },
        }
    end
    local middle, radius = ( i - 1 ) * width, ( outer + inner ) / 2
    slot.x, slot.y = cx + math.sin( middle ) * radius, cy - math.cos( middle ) * radius
end

function ConSuite.OpenWheel()
    slots, selected = {}, nil
    local active = LocalPlayer():GetActiveWeapon()
    local byNumber = {}
    for _, weapon in ipairs( ConSuite.SortedWeapons() ) do
        local number = weapon:GetSlot()
        local slot = byNumber[number]
        if not slot then
            slot = { number = number, weapons = {}, index = 1 }
            byNumber[number] = slot
            table.insert( slots, slot )
        end
        table.insert( slot.weapons, weapon )
        if weapon == active then
            slot.index = #slot.weapons
            selected = #slots
        elseif weapon == remembered[number] and selected ~= #slots then
            slot.index = #slot.weapons
        end
    end
    if #slots == 0 then return end
    for i, slot in ipairs( slots ) do buildShape( slot, i, #slots ) end
    open = true
end

function ConSuite.CloseWheel( cancelled )
    if not open then return end
    open = false
    local slot = slots[selected]
    local weapon = slot and currentWeapon( slot )
    if cancelled or not weapon then return end
    remembered[slot.number] = weapon
    if weapon ~= LocalPlayer():GetActiveWeapon() then input.SelectWeapon( weapon ) end
end

-- Returns true when the wheel uses the press.
function ConSuite.WheelButton( id )
    if not open then return false end
    if id == "b" then
        open = false
        return true
    end
    if id == "rb" then
        local slot = slots[selected]
        if slot then slot.index = slot.index % #slot.weapons + 1 end
        return true
    end
    return false
end

function ConSuite.UpdateWheel( state )
    if not open or state.rx ^ 2 + state.ry ^ 2 < STICK_THRESHOLD ^ 2 then return end
    local angle = math.atan2( state.rx, -state.ry )
    selected = math.floor( angle / ( math.pi * 2 ) * #slots + 0.5 ) % #slots + 1
end

local function weaponName( weapon )
    return language.GetPhrase( weapon:GetPrintName() )
end

hook.Add( "HUDPaint", "ConSuite.Wheel", function()
    if not open then return end
    draw.NoTexture()
    for i, slot in ipairs( slots ) do
        surface.SetDrawColor( i == selected and COLOR_SELECTED or COLOR_SECTOR )
        for _, poly in ipairs( slot.polys ) do surface.DrawPoly( poly ) end
    end
    for _, slot in ipairs( slots ) do
        local weapon = currentWeapon( slot )
        if weapon then draw.SimpleTextOutlined( weaponName( weapon ), "ConSuiteWheel", slot.x, slot.y, COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black ) end
        if #slot.weapons > 1 then
            local _, height = surface.GetTextSize( "0" )
            draw.SimpleTextOutlined( slot.index .. " / " .. #slot.weapons, "ConSuiteWheel", slot.x, slot.y + height, COLOR_COUNT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black )
        end
    end
end )
