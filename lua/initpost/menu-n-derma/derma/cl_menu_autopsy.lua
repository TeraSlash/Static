-- Autopsy Report (client): stores the report the server sends on death and draws it as a
-- docked panel in the main menu (menu item 04). The report is kept on disk so it is still
-- there after reconnecting or restarting the game.

if SERVER then return end

hg = hg or {}

local SAVE_FILE = "static_autopsy_report.json"

-- Edge overlay: same shader as the "low oxygen" screen effect. Raise for stronger grain and
-- darker edges, lower for subtler. The client convar static_autopsy_overlay 0 turns it off.
local OVERLAY_O2 = 24

local cvOverlay = CreateClientConVar("static_autopsy_overlay", "1", true, false, "Moving low-oxygen style edge grain behind the Autopsy Report", 0, 1)

local noiseMat = Material("effects/shaders/zb_grainwhite")
local cvReduce = GetConVar("hg_reduce_screeneffects")

-- ---------------------------------------------------------------------------
-- Storage
-- ---------------------------------------------------------------------------
local function LoadReport()
    if not file.Exists(SAVE_FILE, "DATA") then return nil end
    local data = util.JSONToTable(file.Read(SAVE_FILE, "DATA") or "")
    if istable(data) and data.cause then return data end
    return nil
end

hg.AutopsyReport = hg.AutopsyReport or LoadReport()

net.Receive("Static_AutopsyReport", function()
    local json = net.ReadString()
    local report = util.JSONToTable(json)
    if not istable(report) then return end

    hg.AutopsyReport = report
    hg.AutopsyUnseen = true
    file.Write(SAVE_FILE, json)
end)

-- ---------------------------------------------------------------------------
-- Look (follows the black and white menu)
-- ---------------------------------------------------------------------------
local function S(n)
    return math.floor(n * ScrH() / 1080 + 0.5)
end

local FONT = "Arial"

local function CreateFonts()
    local function make(name, size, weight, italic)
        surface.CreateFont(name, {
            font = FONT,
            size = S(size),
            weight = weight,
            italic = italic or false,
            antialias = true,
            extended = true
        })
    end
    make("ZC_AR_Title", 46, 700)
    make("ZC_AR_Sub", 15, 500)
    make("ZC_AR_Label", 14, 700)
    make("ZC_AR_Meta", 19, 500)
    make("ZC_AR_Cause", 38, 700)
    make("ZC_AR_Card", 26, 600)
    make("ZC_AR_Text", 19, 500)
    make("ZC_AR_Small", 16, 500)
    make("ZC_AR_Num", 15, 700)
    make("ZC_AR_Stamp", 34, 800)
    make("ZC_AR_Quote", 20, 500, true)
end

hook.Add("OnScreenSizeChanged", "Static_AutopsyFonts", CreateFonts)
CreateFonts()

local col_text = Color(238, 238, 241)
local col_dim = Color(154, 154, 160)
local col_label = Color(172, 172, 178)
local col_card = Color(30, 30, 33, 235)
local col_line = Color(255, 255, 255, 40)
local col_white = Color(255, 255, 255)
local col_ink = Color(10, 10, 12)
local col_ink_dim = Color(60, 60, 66)
local col_ink_label = Color(70, 70, 76)
local col_stamp = Color(255, 255, 255, 200)
local col_stamp_line = Color(255, 255, 255, 190)
local col_box_dim = Color(255, 255, 255, 70)
local col_cause = Color(236, 236, 240, 245)
local col_tl_line = Color(255, 255, 255, 120)
local col_figbox = Color(8, 8, 10, 235)
local col_figline = Color(255, 255, 255, 60)

local function FitText(text, font, maxW)
    text = tostring(text or "")
    surface.SetFont(font)
    if surface.GetTextSize(text) <= maxW then return text end
    while #text > 1 and surface.GetTextSize(text .. "...") > maxW do
        text = string.sub(text, 1, (utf8.offset(text, -1) or #text) - 1)
    end
    return text .. "..."
end

local function Text(str, font, x, y, color, ax, ay)
    draw.SimpleText(str, font, x, y, color, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

local function Box(x, y, w, h, color)
    surface.SetDrawColor(color)
    surface.DrawRect(x, y, w, h)
end

local function Outline(x, y, w, h, color, t)
    t = t or 1
    surface.SetDrawColor(color)
    surface.DrawRect(x, y, w, t)
    surface.DrawRect(x, y + h - t, w, t)
    surface.DrawRect(x, y, t, h)
    surface.DrawRect(x + w - t, y, t, h)
end

-- surface.DrawPoly only fills clockwise polygons; drawing both orders makes the winding irrelevant
local function Poly(points)
    surface.DrawPoly(points)
    local rev = {}
    for i = #points, 1, -1 do rev[#rev + 1] = points[i] end
    surface.DrawPoly(rev)
end

local function Circle(cx, cy, r, segs)
    segs = segs or 24
    local pts = {}
    for i = 0, segs - 1 do
        local a = (i / segs) * math.pi * 2
        pts[#pts + 1] = {x = cx + math.cos(a) * r, y = cy + math.sin(a) * r}
    end
    draw.NoTexture()
    Poly(pts)
end

local function OutlinePoly(points)
    for i = 1, #points do
        local a, b = points[i], points[i % #points + 1]
        surface.DrawLine(a.x, a.y, b.x, b.y)
    end
end

-- ---------------------------------------------------------------------------
-- Figure (placeholder: flat silhouette with numbered wound markers)
-- ---------------------------------------------------------------------------
-- positions are fractions of the figure height, x measured from the centre line.
-- The figure faces the viewer, so the subject's left side is on the viewer's right.
local MARKER_POS = {
    head = {0, 0.07},
    neck = {0, 0.128},
    chest = {0, 0.235},
    stomach = {0, 0.35},
    pelvis = {0, 0.46},
    larm = {0.17, 0.30},
    rarm = {-0.17, 0.30},
    lleg = {0.075, 0.72},
    rleg = {-0.075, 0.72},
}

local function LimbQuad(cx, top, x1, y1, x2, y2, w1, w2, H)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len == 0 then return {} end
    local nx, ny = -dy / len, dx / len
    return {
        {x = cx + (x1 + nx * w1 / 2) * H, y = top + (y1 + ny * w1 / 2) * H},
        {x = cx + (x1 - nx * w1 / 2) * H, y = top + (y1 - ny * w1 / 2) * H},
        {x = cx + (x2 - nx * w2 / 2) * H, y = top + (y2 - ny * w2 / 2) * H},
        {x = cx + (x2 + nx * w2 / 2) * H, y = top + (y2 + ny * w2 / 2) * H},
    }
end

local function DrawFigure(x, y, w, H, report, sevByZone, lostSet)
    local cx = x + w / 2
    local top = y

    local function fill(zone, lost)
        if lost then return 0, 0, 0, 0 end
        local sev = sevByZone[zone] or 0
        local c = 38 + sev * 14
        return c, c, c + 3, 255
    end

    local function part(points, zone, lost)
        draw.NoTexture()
        local r, g, b, a = fill(zone, lost)
        if a > 0 then
            surface.SetDrawColor(r, g, b, a)
            Poly(points)
        end
        if lost then
            surface.SetDrawColor(255, 255, 255, 55)
        else
            surface.SetDrawColor(210, 210, 216, 150)
        end
        OutlinePoly(points)
    end

    -- limbs first so the torso sits on top of the shoulders
    part(LimbQuad(cx, top, 0.115, 0.158, 0.165, 0.45, 0.05, 0.034, H), "larm", lostSet.larm)
    part(LimbQuad(cx, top, -0.115, 0.158, -0.165, 0.45, 0.05, 0.034, H), "rarm", lostSet.rarm)
    part(LimbQuad(cx, top, 0.05, 0.50, 0.07, 0.92, 0.09, 0.045, H), "lleg", lostSet.lleg)
    part(LimbQuad(cx, top, -0.05, 0.50, -0.07, 0.92, 0.09, 0.045, H), "rleg", lostSet.rleg)

    -- torso
    local torsoZone = math.max(sevByZone.chest or 0, sevByZone.stomach or 0, sevByZone.pelvis or 0)
    local torso = {
        {x = cx - 0.125 * H, y = top + 0.145 * H},
        {x = cx + 0.125 * H, y = top + 0.145 * H},
        {x = cx + 0.088 * H, y = top + 0.40 * H},
        {x = cx + 0.105 * H, y = top + 0.51 * H},
        {x = cx - 0.105 * H, y = top + 0.51 * H},
        {x = cx - 0.088 * H, y = top + 0.40 * H},
    }
    sevByZone.__torso = torsoZone
    part(torso, "__torso", false)

    -- neck and head
    part({
        {x = cx - 0.02 * H, y = top + 0.11 * H},
        {x = cx + 0.02 * H, y = top + 0.11 * H},
        {x = cx + 0.02 * H, y = top + 0.15 * H},
        {x = cx - 0.02 * H, y = top + 0.15 * H},
    }, "neck", false)

    local headR = 0.056 * H
    local hr, hg_, hb, ha = fill("head", false)
    surface.SetDrawColor(hr, hg_, hb, ha)
    Circle(cx, top + 0.065 * H, headR, 28)
    surface.SetDrawColor(210, 210, 216, 150)
    local pts = {}
    for i = 0, 27 do
        local a = (i / 28) * math.pi * 2
        pts[#pts + 1] = {x = cx + math.cos(a) * headR, y = top + 0.065 * H + math.sin(a) * headR}
    end
    OutlinePoly(pts)

    -- amputation crosses
    for key, zone in pairs({larm = {0.165, 0.45}, rarm = {-0.165, 0.45}, lleg = {0.07, 0.92}, rleg = {-0.07, 0.92}}) do
        if lostSet[key] then
            local px, py = cx + zone[1] * H, top + zone[2] * H
            local s = S(8)
            surface.SetDrawColor(255, 255, 255, 200)
            surface.DrawLine(px - s, py - s, px + s, py + s)
            surface.DrawLine(px - s, py + s, px + s, py - s)
        end
    end

    -- numbered markers
    local used = {}
    for _, f in ipairs(report.findings or {}) do
        local pos = MARKER_POS[f.zone]
        if pos then
            local k = used[f.zone] or 0
            used[f.zone] = k + 1
            local side = (k % 2 == 0) and 1 or -1
            local offset = math.ceil(k / 2) * 0.05 * side
            if k == 0 then offset = 0 end
            local mx = cx + (pos[1] + offset) * H
            local my = top + pos[2] * H + ((f.zone == "larm" or f.zone == "rarm" or f.zone == "lleg" or f.zone == "rleg") and (k * 0.06 * H) or 0)
            local r = S(12)
            surface.SetDrawColor(0, 0, 0, 200)
            Circle(mx, my, r + 2, 20)
            surface.SetDrawColor(255, 255, 255, 255)
            Circle(mx, my, r, 20)
            draw.SimpleText(tostring(f.n or "?"), "ZC_AR_Num", mx, my, col_ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Small pieces
-- ---------------------------------------------------------------------------
local function FormatSeconds(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function Card(x, y, w, h, label, value)
    Box(x, y, w, h, col_card)
    Box(x, y, S(3), h, col_white)
    Text(label, "ZC_AR_Label", x + S(16), y + S(11), col_label)
    Text(FitText(value, "ZC_AR_Card", w - S(32)), "ZC_AR_Card", x + S(16), y + S(36), col_text)
end

local function SectionTitle(x, y, w, title)
    Text(title, "ZC_AR_Label", x, y, col_label)
    Box(x, y + S(24), w, 1, col_line)
end

local function Squares(x, y, sev)
    local size, gap = S(13), S(5)
    for i = 1, 5 do
        local sx = x + (i - 1) * (size + gap)
        if i <= sev then
            Box(sx, y, size, size, col_white)
        else
            Outline(sx, y, size, size, col_box_dim)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Edge overlay: the low-oxygen shader, clipped to the dock
-- ---------------------------------------------------------------------------
local function DrawEdgeOverlay(panel, w, h)
    if not cvOverlay:GetBool() or noiseMat:IsError() then return end

    local mul = (cvReduce and cvReduce:GetBool()) and 0.5 or 1
    local o2 = OVERLAY_O2

    local x, y = panel:LocalToScreen(0, 0)
    render.UpdateScreenEffectTexture()

    noiseMat:SetFloat("$c0_y", 1 - o2 / 200)
    noiseMat:SetFloat("$c0_z", 1)
    noiseMat:SetFloat("$c1_x", math.Clamp(o2 / 200, 0, 2) * mul)
    noiseMat:SetFloat("$c1_y", o2 * 0.05 * mul)
    noiseMat:SetFloat("$c2_x", RealTime() + 10000)

    -- drawn as a textured rect so the menu's own clipping keeps it inside the dock (same as hg.DrawBlur)
    surface.SetMaterial(noiseMat)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRect(-x, -y, ScrW(), ScrH())
end

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local ZONE_LABELS = {
    head = "head", neck = "neck", chest = "chest", stomach = "abdomen", pelvis = "pelvis",
    larm = "left arm", rarm = "right arm", lleg = "left leg", rleg = "right leg",
}

local function DrawEmpty(w, h)
    Text("NO REPORT ON FILE", "ZC_AR_Title", w / 2, h / 2 - S(40), col_text, TEXT_ALIGN_CENTER)
    Text("Your autopsy report will appear here after you die.", "ZC_AR_Meta", w / 2, h / 2 + S(24), col_dim, TEXT_ALIGN_CENTER)
end

local function DrawReport(w, h, report)
    -- ---- header ----
    Text("AUTOPSY REPORT", "ZC_AR_Title", 0, S(4), col_text)
    Text("POST MORTEM EXAMINATION", "ZC_AR_Sub", S(3), S(60), col_label)

    local metaY = S(92)
    local metaX = 0
    local meta = {
        {"SUBJECT", report.subject or "Unknown"},
        {"CASE", "#" .. (report.case or "0000")},
        {"ROUND", report.round or "-"},
        {"LOCATION", (report.map or "?")},
    }
    for _, m in ipairs(meta) do
        Text(m[1], "ZC_AR_Label", metaX, metaY, col_dim)
        local val = FitText(m[2], "ZC_AR_Meta", S(240))
        Text(val, "ZC_AR_Meta", metaX, metaY + S(18), col_text)
        surface.SetFont("ZC_AR_Meta")
        metaX = metaX + math.max(S(150), surface.GetTextSize(val) + S(40))
    end
    if report.time then
        Text(report.time, "ZC_AR_Small", w, S(8), col_dim, TEXT_ALIGN_RIGHT)
    end

    -- stamp
    local stampW, stampH = S(210), S(52)
    local sx, sy = w - stampW - S(10), S(48)
    local m = Matrix()
    m:Translate(Vector(sx + stampW / 2, sy + stampH / 2, 0))
    m:Rotate(Angle(0, -6, 0))
    m:Translate(Vector(-(sx + stampW / 2), -(sy + stampH / 2), 0))
    cam.PushModelMatrix(m, true)
    Outline(sx, sy, stampW, stampH, col_stamp_line, S(3))
    Text("DECEASED", "ZC_AR_Stamp", sx + stampW / 2, sy + stampH / 2, col_stamp, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.PopModelMatrix()

    Box(0, S(124), w, 1, col_line)

    -- ---- figure column ----
    local leftW = S(380)
    local bodyTop = S(146)
    local sevByZone = {}
    for _, f in ipairs(report.findings or {}) do
        sevByZone[f.zone] = math.max(sevByZone[f.zone] or 0, f.sev or 0)
    end
    local lostSet = {}
    for _, name in ipairs(report.lost or {}) do
        if name == "Left arm" then lostSet.larm = true
        elseif name == "Right arm" then lostSet.rarm = true
        elseif name == "Left leg" then lostSet.lleg = true
        elseif name == "Right leg" then lostSet.rleg = true end
    end

    local boxY, boxH = bodyTop, h - bodyTop - S(140)
    Box(0, boxY, leftW, boxH, col_figbox)
    Outline(0, boxY, leftW, boxH, col_figline)
    Text("[ CHARACTER VISUAL ]", "ZC_AR_Label", leftW / 2, boxY + S(12), col_dim, TEXT_ALIGN_CENTER)
    DrawFigure(0, boxY + S(60), leftW, boxH - S(130), report, sevByZone, lostSet)
    Text("FRONT", "ZC_AR_Label", S(14), boxY + boxH - S(26), col_dim)
    Text(#(report.findings or {}) .. " WOUNDS", "ZC_AR_Label", leftW - S(14), boxY + boxH - S(26), col_dim, TEXT_ALIGN_RIGHT)


    -- ---- right column ----
    local rx = leftW + S(34)
    local rw = w - rx

    -- cause of death
    Box(rx, bodyTop, rw, S(104), col_cause)
    Text("CAUSE OF DEATH", "ZC_AR_Label", rx + S(20), bodyTop + S(12), col_ink_label)
    Text(FitText(string.upper(report.cause or "Unknown"), "ZC_AR_Cause", rw - S(40)), "ZC_AR_Cause", rx + S(20), bodyTop + S(32), col_ink)
    Text(FitText(report.detail or "", "ZC_AR_Small", rw - S(40)), "ZC_AR_Small", rx + S(20), bodyTop + S(78), col_ink_dim)

    -- cards
    local cardsY = bodyTop + S(124)
    local gap = S(16)
    local cw = math.floor((rw - gap * 2) / 3)
    Card(rx, cardsY, cw, S(88), "SURVIVED", FormatSeconds(report.survived))
    Card(rx + cw + gap, cardsY, cw, S(88), "KILLED BY", report.killer or "Unknown")
    Card(rx + (cw + gap) * 2, cardsY, cw, S(88), "WEAPON", report.weapon or (report.kind and string.upper(string.sub(report.kind, 1, 1)) .. string.sub(report.kind, 2)) or "Unknown")

    -- findings
    local fy = cardsY + S(112)
    SectionTitle(rx, fy, rw, "FINDINGS")
    local rowY = fy + S(36)
    local findings = report.findings or {}
    if #findings == 0 then
        Text("No significant injuries recorded.", "ZC_AR_Text", rx, rowY, col_dim)
        rowY = rowY + S(32)
    end
    for i, f in ipairs(findings) do
        if i > 8 then break end
        local ry = rowY + (i - 1) * S(30)
        Box(rx, ry, S(24), S(24), col_white)
        Text(tostring(f.n or i), "ZC_AR_Num", rx + S(12), ry + S(12), col_ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        Text(FitText(f.label, "ZC_AR_Text", rw - S(300)), "ZC_AR_Text", rx + S(38), ry + S(2), col_text)
        Text(ZONE_LABELS[f.zone] or f.zone or "", "ZC_AR_Small", rx + rw - S(150), ry + S(4), col_dim, TEXT_ALIGN_RIGHT)
        Squares(rx + rw - S(5 * 13 + 4 * 5), ry + S(5), f.sev or 0)
    end

    -- limbs lost / last words, side by side
    local ly = math.max(rowY + math.min(#findings, 8) * S(30), rowY + S(32)) + S(14)
    local colW = math.floor((rw - S(30)) / 2)

    SectionTitle(rx, ly, colW, "LIMBS LOST")
    local ty = ly + S(38)
    local lostText = (#(report.lost or {}) > 0) and table.concat(report.lost, ", ") or "NONE"
    surface.SetFont("ZC_AR_Label")
    local lw = math.min(colW, surface.GetTextSize(lostText) + S(26))
    Box(rx, ty, lw, S(30), col_card)
    Outline(rx, ty, lw, S(30), col_figline)
    Text(FitText(lostText, "ZC_AR_Label", colW - S(20)), "ZC_AR_Label", rx + S(13), ty + S(15), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    Text("Hits taken: " .. tostring(report.hits or 0), "ZC_AR_Small", rx, ty + S(44), col_dim)
    if #(report.dislocated or {}) > 0 then
        Text("Dislocated: " .. table.concat(report.dislocated, ", "), "ZC_AR_Small", rx, ty + S(66), col_dim)
    end

    local tx = rx + colW + S(30)
    SectionTitle(tx, ly, colW, "LAST THOUGHT")
    local words = report.words and ("\"" .. report.words .. "\"") or "(said nothing)"
    Box(tx, ly + S(38), S(3), S(30), col_white)
    Text(FitText(words, "ZC_AR_Quote", colW - S(20)), "ZC_AR_Quote", tx + S(16), ly + S(53), report.words and col_text or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    -- timeline of death, full width along the bottom
    local tlY = h - S(112)
    Box(0, tlY - S(14), w, 1, col_line)
    Text("TIMELINE OF DEATH", "ZC_AR_Label", 0, tlY, col_label)

    local tl = report.timeline or {}
    local first = tl[1] and (tl[1].dt or 0) or 0
    if #tl == 1 then first = -1 end
    local span = math.max(0 - first, 0.1)
    local lineX, lineW = S(10), w - S(20)
    local lineY = tlY + S(52)
    Box(lineX, lineY - 1, lineW, 3, col_tl_line)

    local lastLabelRight, lastTimeRight = -1000, -1000
    for i, e in ipairs(tl) do
        local frac = math.Clamp(((e.dt or 0) - first) / span, 0, 1)
        local ex = math.floor(lineX + lineW * frac)
        Box(ex - 1, lineY - S(8), 2, S(16), col_white)

        local label = string.upper(e.text or "")
        surface.SetFont("ZC_AR_Label")
        local lblW = surface.GetTextSize(label)
        local lx = math.Clamp(ex - lblW / 2, 0, w - lblW)
        if lx > lastLabelRight + S(10) then
            Text(label, "ZC_AR_Label", lx, lineY - S(30), col_text)
            lastLabelRight = lx + lblW
        end

        local stamp = FormatSeconds((e.dt or 0) - first)
        surface.SetFont("ZC_AR_Small")
        local stW = surface.GetTextSize(stamp)
        local sx = math.Clamp(ex - stW / 2, 0, w - stW)
        if sx > lastTimeRight + S(10) then
            Text(stamp, "ZC_AR_Small", sx, lineY + S(14), col_dim)
            lastTimeRight = sx + stW
        end
    end
end

function hg.DrawAutopsyReport(ParentPanel)
    hg.AutopsyUnseen = false

    local view = vgui.Create("DPanel", ParentPanel)
    view:Dock(FILL)
    view:SetAlpha(0)
    view:AlphaTo(255, 0.2, 0)
    view.Paint = function(self, w, h)
        local report = hg.AutopsyReport
        if not istable(report) then
            DrawEmpty(w, h)
            return
        end
        DrawReport(w, h, report)
    end

    -- moving grain and darkened edges over the whole dock, behind nothing clickable
    local dock = ParentPanel:GetParent()
    if IsValid(dock) then
        local overlay = vgui.Create("DPanel", dock)
        overlay:SetPos(0, 0)
        overlay:SetSize(dock:GetSize())
        overlay:SetMouseInputEnabled(false)
        overlay:SetKeyboardInputEnabled(false)
        overlay:SetZPos(100)
        overlay.Paint = function(self, w, h)
            DrawEdgeOverlay(self, w, h)
        end
        overlay.Think = function(self)
            if not IsValid(dock) then self:Remove() end
        end
    end
end

hg.StaticMenu = hg.StaticMenu or {}
hg.StaticMenu.DrawAutopsy = hg.DrawAutopsyReport
