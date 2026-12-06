-- Body diagram HUD: a small figure of the player you are playing as, showing injured, dislocated and
-- missing limbs. It reads the organism once every 2 seconds on purpose: cheap, and it keeps the
-- display from flickering with every tick of pain or bleeding.

if SERVER then return end

local REFRESH = 2 -- seconds between readings

local cvEnable = CreateClientConVar("static_body_diagram", "1", true, false, "Show the body diagram HUD (injuries of your own character)", 0, 1)
local cvScale = CreateClientConVar("static_body_diagram_scale", "1", true, false, "Size of the body diagram HUD", 0.5, 2)

local function S(n)
    return math.floor(n * ScrH() / 1080 * cvScale:GetFloat() + 0.5)
end

local FONT = "Arial"
local function CreateFonts()
    local size = math.floor(13 * ScrH() / 1080 * cvScale:GetFloat() + 0.5)
    surface.CreateFont("ZC_BD_Label", {font = FONT, size = math.max(size, 9), weight = 700, antialias = true, extended = true})
end
hook.Add("OnScreenSizeChanged", "Static_BodyDiagramFonts", CreateFonts)
cvars.AddChangeCallback("static_body_diagram_scale", function() CreateFonts() end, "static_body_diagram")
CreateFonts()

local LIMB_KEYS = {"larm", "rarm", "lleg", "rleg"}

-- last reading, and what is currently shown (eased towards the reading)
local snap = nil
local nextRead = 0
local shown = {head = 0, chest = 0, stomach = 0, pelvis = 0, larm = 0, rarm = 0, lleg = 0, rleg = 0, blood = 1, pain = 0, cons = 1}
local fade = 0

local function Sev(...)
    local v = 0
    for i = 1, select("#", ...) do
        local n = select(i, ...)
        if isnumber(n) and n > v then v = n end
    end
    return math.Clamp(v, 0, 1)
end

local function Read(org)
    local lungs = 0
    if istable(org.lungsL) and isnumber(org.lungsL[1]) then lungs = math.max(lungs, org.lungsL[1]) end
    if istable(org.lungsR) and isnumber(org.lungsR[1]) then lungs = math.max(lungs, org.lungsR[1]) end

    local s = {
        head = Sev(org.skull, org.brain, org.jaw),
        chest = Sev(org.chest, org.spine1, org.spine2, org.heart, lungs),
        stomach = Sev(org.stomach, org.liver, org.intestines, org.spine3),
        pelvis = Sev(org.pelvis),
        larm = Sev(org.larm),
        rarm = Sev(org.rarm),
        lleg = Sev(org.lleg),
        rleg = Sev(org.rleg),
        blood = math.Clamp((org.blood or 5000) / 5000, 0, 1),
        pain = math.Clamp((org.pain or 0) / 100, 0, 1),
        cons = math.Clamp(org.consciousness or 1, 0, 1),
        bleeding = ((org.bleed or 0) + (org.internalBleed or 0)) > 0.05,
        otrub = org.otrub and true or false,
        headLost = org.headamputated and true or false,
        lost = {},
        dislocated = {},
    }

    for _, k in ipairs(LIMB_KEYS) do
        if org[k .. "amputated"] then s.lost[k] = true end
        if org[k .. "dislocation"] then s.dislocated[k] = true end
    end
    if org.headamputated then s.head = 1 end

    return s
end

-- ---------------------------------------------------------------------------
-- Drawing helpers
-- ---------------------------------------------------------------------------
-- surface.DrawPoly only fills clockwise polygons; drawing both orders makes the winding irrelevant
local function Poly(points)
    surface.DrawPoly(points)
    local rev = {}
    for i = #points, 1, -1 do rev[#rev + 1] = points[i] end
    surface.DrawPoly(rev)
end

local function OutlinePoly(points)
    for i = 1, #points do
        local a, b = points[i], points[i % #points + 1]
        surface.DrawLine(a.x, a.y, b.x, b.y)
    end
end

local function LimbQuad(cx, top, x1, y1, x2, y2, w1, w2, H)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    local nx, ny = -dy / len, dx / len
    return {
        {x = cx + (x1 + nx * w1 / 2) * H, y = top + (y1 + ny * w1 / 2) * H},
        {x = cx + (x1 - nx * w1 / 2) * H, y = top + (y1 - ny * w1 / 2) * H},
        {x = cx + (x2 - nx * w2 / 2) * H, y = top + (y2 - ny * w2 / 2) * H},
        {x = cx + (x2 + nx * w2 / 2) * H, y = top + (y2 + ny * w2 / 2) * H},
    }
end

local function Circle(cx, cy, r, segs)
    local pts = {}
    for i = 0, segs - 1 do
        local a = (i / segs) * math.pi * 2
        pts[#pts + 1] = {x = cx + math.cos(a) * r, y = cy + math.sin(a) * r}
    end
    return pts
end

local function Part(points, sev, lost, dislocated, alpha)
    draw.NoTexture()
    if lost then
        surface.SetDrawColor(255, 255, 255, 60 * alpha)
        OutlinePoly(points)
        return
    end

    -- healthy is dark grey; the worse the injury, the whiter it gets
    local c = 46 + sev * 200
    surface.SetDrawColor(c, c, c + 2, 235 * alpha)
    Poly(points)

    surface.SetDrawColor(220, 220, 226, (dislocated and 255 or 130) * alpha)
    OutlinePoly(points)
end

local function Bar(x, y, w, h, frac, alpha)
    surface.SetDrawColor(255, 255, 255, 40 * alpha)
    surface.DrawRect(x, y, w, h)
    surface.SetDrawColor(255, 255, 255, 220 * alpha)
    surface.DrawRect(x, y, math.floor(w * math.Clamp(frac, 0, 1)), h)
end

-- ---------------------------------------------------------------------------
-- HUD
-- ---------------------------------------------------------------------------
hook.Add("HUDPaint", "Static_BodyDiagram", function()
    local ply = LocalPlayer()
    local visible = cvEnable:GetBool()
        and IsValid(ply) and ply:Alive()
        and ply.organism and ply.organism.alive ~= false
        and not (MainMenu and IsValid(MainMenu))
        and not gui.IsGameUIVisible()

    fade = math.Approach(fade, visible and 1 or 0, FrameTime() * 4)
    if fade <= 0.01 then
        snap = nil -- read again right away when it comes back
        return
    end

    local now = SysTime()
    if not snap or now >= nextRead then
        snap = Read(ply.organism)
        nextRead = now + REFRESH
    end

    -- ease towards the reading so a refresh slides rather than snaps
    local k = math.min(FrameTime() * 5, 1)
    for key in pairs(shown) do
        shown[key] = Lerp(k, shown[key], snap[key] or shown[key])
    end

    local a = fade
    local W, H = S(150), S(300)
    local x = S(36)
    local y = ScrH() - H - S(40)

    -- plate
    surface.SetDrawColor(14, 14, 16, 170 * a)
    surface.DrawRect(x, y, W, H)
    surface.SetDrawColor(255, 255, 255, 200 * a)
    surface.DrawRect(x, y, S(3), H)

    draw.SimpleText("BODY", "ZC_BD_Label", x + S(14), y + S(8), Color(172, 172, 178, 255 * a))
    if snap.bleeding then
        draw.SimpleText("BLEEDING", "ZC_BD_Label", x + W - S(10), y + S(8), Color(255, 255, 255, 255 * a), TEXT_ALIGN_RIGHT)
    elseif snap.otrub then
        draw.SimpleText("UNCONSCIOUS", "ZC_BD_Label", x + W - S(10), y + S(8), Color(255, 255, 255, 255 * a), TEXT_ALIGN_RIGHT)
    end

    -- figure
    local fh = S(205)
    local cx = x + W / 2
    local top = y + S(30)
    local lost, dis = snap.lost, snap.dislocated

    Part(LimbQuad(cx, top, 0.115, 0.158, 0.165, 0.45, 0.05, 0.034, fh), shown.larm, lost.larm, dis.larm, a)
    Part(LimbQuad(cx, top, -0.115, 0.158, -0.165, 0.45, 0.05, 0.034, fh), shown.rarm, lost.rarm, dis.rarm, a)
    Part(LimbQuad(cx, top, 0.05, 0.50, 0.07, 0.92, 0.09, 0.045, fh), shown.lleg, lost.lleg, dis.lleg, a)
    Part(LimbQuad(cx, top, -0.05, 0.50, -0.07, 0.92, 0.09, 0.045, fh), shown.rleg, lost.rleg, dis.rleg, a)

    -- torso in three bands so chest, stomach and pelvis can show their own state
    local function band(y1, hw1, y2, hw2, sev)
        Part({
            {x = cx - hw1 * fh, y = top + y1 * fh},
            {x = cx + hw1 * fh, y = top + y1 * fh},
            {x = cx + hw2 * fh, y = top + y2 * fh},
            {x = cx - hw2 * fh, y = top + y2 * fh},
        }, sev, false, false, a)
    end
    band(0.145, 0.125, 0.29, 0.105, shown.chest)
    band(0.29, 0.105, 0.40, 0.088, shown.stomach)
    band(0.40, 0.088, 0.51, 0.105, shown.pelvis)

    Part({
        {x = cx - 0.02 * fh, y = top + 0.11 * fh},
        {x = cx + 0.02 * fh, y = top + 0.11 * fh},
        {x = cx + 0.02 * fh, y = top + 0.15 * fh},
        {x = cx - 0.02 * fh, y = top + 0.15 * fh},
    }, shown.head * 0.6, false, false, a)
    Part(Circle(cx, top + 0.065 * fh, 0.056 * fh, 24), shown.head, snap.headLost, false, a)

    -- crosses on missing limbs
    local ends = {larm = {0.165, 0.45}, rarm = {-0.165, 0.45}, lleg = {0.07, 0.92}, rleg = {-0.07, 0.92}}
    for key, pos in pairs(ends) do
        if lost[key] then
            local px, py, s = cx + pos[1] * fh, top + pos[2] * fh, S(6)
            surface.SetDrawColor(255, 255, 255, 200 * a)
            surface.DrawLine(px - s, py - s, px + s, py + s)
            surface.DrawLine(px - s, py + s, px + s, py - s)
        end
    end

    -- vitals
    local by = y + H - S(58)
    local bw = W - S(28)
    local bx = x + S(14)
    draw.SimpleText("BLOOD", "ZC_BD_Label", bx, by - S(1), Color(172, 172, 178, 255 * a))
    Bar(bx + S(52), by + S(3), bw - S(52), S(6), shown.blood, a)
    draw.SimpleText("PAIN", "ZC_BD_Label", bx, by + S(17), Color(172, 172, 178, 255 * a))
    Bar(bx + S(52), by + S(21), bw - S(52), S(6), shown.pain, a)
    draw.SimpleText("AWARE", "ZC_BD_Label", bx, by + S(35), Color(172, 172, 178, 255 * a))
    Bar(bx + S(52), by + S(39), bw - S(52), S(6), shown.cons, a)
end)
