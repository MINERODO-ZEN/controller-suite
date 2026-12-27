-- Tool list of Advanced Toolgun [Hotbar] (Workshop 2806571951, required for this action).
-- While the list button is held: D-pad up and down pick a tool, right switches tabs, left opens Favorites.

local REPEAT_DELAY, REPEAT_INTERVAL = 0.35, 0.1
-- Same pose the addon uses while its own key is held.
local RAISED_POS, RAISED_ANG, RAISE_SPEED = Vector( -6, -6, -2 ), Angle( -25, 0, 0 ), 10

local open = false
local raised = 0             -- 0..1
local scrolling, repeatAt    -- button id held for scrolling, time of the next step

local function hasToolgun()
    local weapon = LocalPlayer():GetActiveWeapon()
    return IsValid( weapon ) and weapon:GetClass() == "gmod_tool"
end

function ConSuite.HasToolList()
    return AdvToolgun ~= nil and isfunction( AdvToolgun.Scroll )
end

function ConSuite.CanOpenTools() return ConSuite.HasToolList() and hasToolgun() end
function ConSuite.ToolsOpen() return open end
function ConSuite.OpenTools() open = true end
function ConSuite.CloseTools() open, scrolling = false, nil end

local function scroll( id ) AdvToolgun:Scroll( id == "up" and -1 or 1 ) end

-- Returns true when the tool list uses the press.
function ConSuite.ToolButton( id )
    if not open or not ConSuite.CanOpenTools() then return false end
    if id == "up" or id == "down" then
        scroll( id )
        scrolling, repeatAt = id, RealTime() + REPEAT_DELAY
    elseif id == "right" then
        AdvToolgun:ToggleTab()
    elseif id == "left" then
        AdvToolgun:OpenFavorites()
    else
        return false
    end
    return true
end

function ConSuite.UpdateTools( buttons )
    if not scrolling then return end
    if not ConSuite.CanOpenTools() or bit.band( buttons, ConSuite.ButtonBits[scrolling] ) == 0 then
        scrolling = nil
    elseif RealTime() >= repeatAt then
        repeatAt = RealTime() + REPEAT_INTERVAL
        scroll( scrolling )
    end
end

-- The addon only raises the gun for its own keyboard key.
hook.Add( "CalcViewModelView", "ConSuite.Tools", function( weapon, _, _, _, pos, ang )
    if not open and raised == 0 then return end
    if not IsValid( weapon ) or weapon:GetClass() ~= "gmod_tool" then raised = 0 return end

    local animate = GetConVar( "adv_toolgun_anim" )
    local goal = open and ( not animate or animate:GetBool() ) and 1 or 0
    raised = Lerp( math.min( FrameTime() * RAISE_SPEED, 1 ), raised, goal )
    if goal == 0 and raised < 0.005 then raised = 0 return end

    local eye = LocalPlayer():EyeAngles()
    local offset = RAISED_POS * raised
    return pos + eye:Right() * offset.x + eye:Up() * offset.y + eye:Forward() * offset.z, ang + RAISED_ANG * raised
end )
