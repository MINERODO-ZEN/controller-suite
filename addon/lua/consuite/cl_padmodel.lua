-- The controller model in the settings menu. Every button of the models has its own material, named after the button's
-- id ("ps_a", "xb_lt"), which is replaced to highlight it. The models face +X, are 16 units wide and centred on 0, 0, 0.

local FOV = 30
local WIDTH = 19                  -- units that fit across the pane
local TILT_SPEED = 8

local SHOULDER = { lb = true, rb = true, lt = true, rt = true }
local PADS = {
    ps = { model = "models/consuite/ps.mdl", tilt = 15, shoulderTilt = 65 },
    xb = { model = "models/consuite/xb.mdl", tilt = 25, shoulderTilt = 70 },
}

-- Direction, and brightness as red, green, blue.
local LIGHTS = {
    { BOX_FRONT, 0.9, 0.9, 0.95 }, { BOX_TOP, 1.6, 1.6, 1.6 }, { BOX_LEFT, 0.5, 0.5, 0.55 },
    { BOX_RIGHT, 0.7, 0.7, 0.75 }, { BOX_BACK, 0.4, 0.4, 0.45 }, { BOX_BOTTOM, 0.25, 0.25, 0.3 },
}

local entity, shown               -- shown = "ps" or "xb"
local highlighted
local tilt = 0

local function highlightMaterial( id )
    if shown == "xb" then return "models/consuite/xb_on" end
    return id:sub( 1, 5 ) == "touch" and "models/consuite/ps_1011_on" or "models/consuite/ps_1001_on"
end

local function setHighlight( id )
    if id == highlighted then return end
    highlighted = id
    entity:SetSubMaterial()
    if not id then return end
    for i, path in ipairs( entity:GetMaterials() ) do
        if string.GetFileFromFilename( path ) == shown .. "_" .. id then entity:SetSubMaterial( i - 1, highlightMaterial( id ) ) end
    end
end

function ConSuite.RemovePad()
    if IsValid( entity ) then entity:Remove() end
    entity, shown, highlighted = nil, nil, nil
end

-- Draws the model for the connected pad in a pane, with a button highlighted. Without a pad it is the Xbox one.
function ConSuite.PaintPad( x, y, w, h, id )
    local pad = ConSuite.GetPad()
    local kind = pad and pad.type:sub( 1, 2 ) == "ps" and "ps" or "xb"
    if kind ~= shown or not IsValid( entity ) then
        ConSuite.RemovePad()
        entity = ClientsideModel( PADS[kind].model, RENDERGROUP_OTHER )
        if not IsValid( entity ) then return end
        entity:SetNoDraw( true )
        shown, tilt = kind, PADS[kind].tilt
    end
    setHighlight( id )
    tilt = Lerp( 1 - math.exp( -RealFrameTime() * TILT_SPEED ), tilt, SHOULDER[id] and PADS[kind].shoulderTilt or PADS[kind].tilt )
    entity:SetAngles( Angle( tilt, 0, 0 ) )
    entity:SetupBones()

    local distance = WIDTH / 2 / math.tan( math.rad( FOV / 2 ) )
    cam.Start3D( Vector( distance, 0, 0 ), Angle( 0, 180, 0 ), FOV, x, y, w, h, 1, 200 )
    render.SuppressEngineLighting( true )
    render.SetLightingOrigin( vector_origin )
    render.ResetModelLighting( 0.3, 0.3, 0.3 )
    render.SetColorModulation( 1, 1, 1 )
    render.SetBlend( 1 )
    for _, light in ipairs( LIGHTS ) do render.SetModelLighting( unpack( light ) ) end
    entity:DrawModel()
    render.SuppressEngineLighting( false )
    cam.End3D()
end
