-- Autopsy Report (client): stores the report the server sends on death and draws it as a
-- docked panel in the main menu (menu item 04). The report is kept on disk so it is still
-- there after reconnecting or restarting the game.

if SERVER then return end

hg = hg or {}

local SAVE_FILE = "static_autopsy_report.json"

-- Edge overlay: same shader as the "low oxygen" screen effect. Raise for stronger grain and
-- darker edges, lower for subtler. The client convar static_autopsy_overlay 0 turns it off.
local OVERLAY_O2 = 24

local cvTilt = CreateClientConVar("static_autopsy_stamp_tilt", "1", true, false, "Tilt the DECEASED stamp (0 = draw it straight)", 0, 1)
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

-- wraps text into lines no wider than maxW
local function WrapText(text, font, maxW)
    surface.SetFont(font)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(text or ""), "%S+") do
        local try = (line == "") and word or (line .. " " .. word)
        if line ~= "" and surface.GetTextSize(try) > maxW then
            lines[#lines + 1] = line
            line = word
        else
            line = try
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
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
-- Figure: the health dummy (head / thorax / stomach / two arms / two legs) with numbered wound markers on top
-- ---------------------------------------------------------------------------
-- Traced from the health dummy picture: every part as an outline (poly) plus the triangles that fill it.
-- Coordinates are fractions of the figure height; x is measured from the centre line, y from the top of the head.
local DUMMY = {
    head = {
        poly = {-0.0175, 0.1211, -0.0249, 0.1214, -0.0337, 0.1191, -0.0411, 0.1128, -0.0446, 0.1072, -0.0492, 0.0823, -0.0479, 0.0449, -0.0462, 0.0362, -0.0377, 0.0175, -0.0324, 0.011, -0.0262, 0.0065, -0.0087, -0.0005, 0.0087, -0.0006, 0.0187, 0.0013, 0.0287, 0.0061, 0.0362, 0.0119, 0.0459, 0.0237, 0.0531, 0.0362, 0.0579, 0.0561, 0.054, 0.0786, 0.0437, 0.0985, 0.0287, 0.1145, 0.0237, 0.1163},
        tris = {0.0237, 0.1163, -0.0175, 0.1211, -0.0249, 0.1214, 0.0237, 0.1163, -0.0249, 0.1214, -0.0337, 0.1191, 0.0237, 0.1163, -0.0337, 0.1191, -0.0411, 0.1128, 0.0237, 0.1163, -0.0411, 0.1128, -0.0446, 0.1072, 0.0237, 0.1163, -0.0446, 0.1072, -0.0492, 0.0823, 0.0237, 0.1163, -0.0492, 0.0823, -0.0479, 0.0449, 0.0237, 0.1163, -0.0479, 0.0449, -0.0462, 0.0362, 0.0237, 0.1163, -0.0462, 0.0362, -0.0377, 0.0175, 0.0237, 0.1163, -0.0377, 0.0175, -0.0324, 0.011, 0.0237, 0.1163, -0.0324, 0.011, -0.0262, 0.0065, 0.0237, 0.1163, -0.0262, 0.0065, -0.0087, -0.0005, 0.0237, 0.1163, -0.0087, -0.0005, 0.0087, -0.0006, 0.0237, 0.1163, 0.0087, -0.0006, 0.0187, 0.0013, 0.0237, 0.1163, 0.0187, 0.0013, 0.0287, 0.0061, 0.0237, 0.1163, 0.0287, 0.0061, 0.0362, 0.0119, 0.0237, 0.1163, 0.0362, 0.0119, 0.0459, 0.0237, 0.0237, 0.1163, 0.0459, 0.0237, 0.0531, 0.0362, 0.0237, 0.1163, 0.0531, 0.0362, 0.0579, 0.0561, 0.0237, 0.1163, 0.0579, 0.0561, 0.054, 0.0786, 0.0237, 0.1163, 0.054, 0.0786, 0.0437, 0.0985, 0.0437, 0.0985, 0.0287, 0.1145, 0.0237, 0.1163},
    },
    chest = {
        poly = {0.0636, 0.3394, 0.0524, 0.3374, 0.0262, 0.3239, 0, 0.315, -0.02, 0.3149, -0.0449, 0.3186, -0.0823, 0.3321, -0.0885, 0.3311, -0.0948, 0.3254, -0.0965, 0.3204, -0.0965, 0.3092, -0.0907, 0.2731, -0.0888, 0.2506, -0.0812, 0.2082, -0.0691, 0.1746, -0.0629, 0.1621, -0.0561, 0.1517, -0.0449, 0.1414, -0.0374, 0.1392, 0.0461, 0.1316, 0.0698, 0.139, 0.0817, 0.1484, 0.0823, 0.1584, 0.0672, 0.1858, 0.0645, 0.1945, 0.0631, 0.207, 0.0665, 0.2219, 0.0873, 0.2656, 0.0926, 0.2855, 0.0927, 0.2968, 0.0905, 0.3042, 0.0771, 0.3292, 0.0711, 0.3358},
        tris = {0.0711, 0.3358, 0.0636, 0.3394, 0.0524, 0.3374, 0.0711, 0.3358, 0.0524, 0.3374, 0.0262, 0.3239, 0.0711, 0.3358, 0.0262, 0.3239, 0, 0.315, -0.0449, 0.3186, -0.0823, 0.3321, -0.0885, 0.3311, -0.0449, 0.3186, -0.0885, 0.3311, -0.0948, 0.3254, -0.02, 0.3149, -0.0449, 0.3186, -0.0948, 0.3254, -0.02, 0.3149, -0.0948, 0.3254, -0.0965, 0.3204, -0.02, 0.3149, -0.0965, 0.3204, -0.0965, 0.3092, 0, 0.315, -0.02, 0.3149, -0.0965, 0.3092, 0, 0.315, -0.0965, 0.3092, -0.0907, 0.2731, 0.0711, 0.3358, 0, 0.315, -0.0907, 0.2731, 0.0711, 0.3358, -0.0907, 0.2731, -0.0888, 0.2506, 0.0711, 0.3358, -0.0888, 0.2506, -0.0812, 0.2082, 0.0711, 0.3358, -0.0812, 0.2082, -0.0691, 0.1746, 0.0711, 0.3358, -0.0691, 0.1746, -0.0629, 0.1621, 0.0711, 0.3358, -0.0629, 0.1621, -0.0561, 0.1517, 0.0711, 0.3358, -0.0561, 0.1517, -0.0449, 0.1414, 0.0711, 0.3358, -0.0449, 0.1414, -0.0374, 0.1392, 0.0711, 0.3358, -0.0374, 0.1392, 0.0461, 0.1316, 0.0461, 0.1316, 0.0698, 0.139, 0.0817, 0.1484, 0.0461, 0.1316, 0.0817, 0.1484, 0.0823, 0.1584, 0.0461, 0.1316, 0.0823, 0.1584, 0.0672, 0.1858, 0.0461, 0.1316, 0.0672, 0.1858, 0.0645, 0.1945, 0.0461, 0.1316, 0.0645, 0.1945, 0.0631, 0.207, 0.0711, 0.3358, 0.0461, 0.1316, 0.0631, 0.207, 0.0711, 0.3358, 0.0631, 0.207, 0.0665, 0.2219, 0.0711, 0.3358, 0.0665, 0.2219, 0.0873, 0.2656, 0.0711, 0.3358, 0.0873, 0.2656, 0.0926, 0.2855, 0.0711, 0.3358, 0.0926, 0.2855, 0.0927, 0.2968, 0.0711, 0.3358, 0.0927, 0.2968, 0.0905, 0.3042, 0.0905, 0.3042, 0.0771, 0.3292, 0.0711, 0.3358},
    },
    belly = {
        poly = {-0.01, 0.4752, -0.0175, 0.4755, -0.0237, 0.4731, -0.0524, 0.4488, -0.091, 0.4407, -0.096, 0.438, -0.1008, 0.4327, -0.1041, 0.4152, -0.1005, 0.399, -0.0998, 0.3728, -0.0945, 0.3591, -0.086, 0.3515, -0.0411, 0.335, -0.02, 0.3324, -0.0037, 0.3324, 0.01, 0.3357, 0.0299, 0.3434, 0.0561, 0.3576, 0.0663, 0.3678, 0.069, 0.3766, 0.0691, 0.3928, 0.0639, 0.4277, 0.0613, 0.4339, 0.0499, 0.4424, 0.0313, 0.4464, 0.0224, 0.4503, 0.0112, 0.4585, 0.0037, 0.4664},
        tris = {0.0037, 0.4664, -0.01, 0.4752, -0.0175, 0.4755, 0.0037, 0.4664, -0.0175, 0.4755, -0.0237, 0.4731, 0.0037, 0.4664, -0.0237, 0.4731, -0.0524, 0.4488, -0.0524, 0.4488, -0.091, 0.4407, -0.096, 0.438, -0.0524, 0.4488, -0.096, 0.438, -0.1008, 0.4327, 0.0037, 0.4664, -0.0524, 0.4488, -0.1008, 0.4327, 0.0037, 0.4664, -0.1008, 0.4327, -0.1041, 0.4152, 0.0037, 0.4664, -0.1041, 0.4152, -0.1005, 0.399, 0.0037, 0.4664, -0.1005, 0.399, -0.0998, 0.3728, 0.0037, 0.4664, -0.0998, 0.3728, -0.0945, 0.3591, 0.0037, 0.4664, -0.0945, 0.3591, -0.086, 0.3515, 0.0037, 0.4664, -0.086, 0.3515, -0.0411, 0.335, 0.0037, 0.4664, -0.0411, 0.335, -0.02, 0.3324, 0.0037, 0.4664, -0.02, 0.3324, -0.0037, 0.3324, 0.0037, 0.4664, -0.0037, 0.3324, 0.01, 0.3357, 0.0037, 0.4664, 0.01, 0.3357, 0.0299, 0.3434, 0.0037, 0.4664, 0.0299, 0.3434, 0.0561, 0.3576, 0.0037, 0.4664, 0.0561, 0.3576, 0.0663, 0.3678, 0.0037, 0.4664, 0.0663, 0.3678, 0.069, 0.3766, 0.0037, 0.4664, 0.069, 0.3766, 0.0691, 0.3928, 0.0691, 0.3928, 0.0639, 0.4277, 0.0613, 0.4339, 0.0691, 0.3928, 0.0613, 0.4339, 0.0499, 0.4424, 0.0691, 0.3928, 0.0499, 0.4424, 0.0313, 0.4464, 0.0691, 0.3928, 0.0313, 0.4464, 0.0224, 0.4503, 0.0691, 0.3928, 0.0224, 0.4503, 0.0112, 0.4585, 0.0691, 0.3928, 0.0112, 0.4585, 0.0037, 0.4664},
    },
    larm = {
        poly = {0.1621, 0.5326, 0.1509, 0.5315, 0.1446, 0.5284, 0.1356, 0.5187, 0.133, 0.5112, 0.1349, 0.4975, 0.1534, 0.4784, 0.1577, 0.4701, 0.1601, 0.4601, 0.1613, 0.4377, 0.1545, 0.4065, 0.1485, 0.3678, 0.1422, 0.3529, 0.1192, 0.3142, 0.111, 0.2943, 0.1024, 0.2631, 0.0859, 0.2282, 0.0795, 0.2082, 0.0795, 0.1945, 0.0849, 0.1796, 0.0993, 0.1646, 0.106, 0.1616, 0.1147, 0.1621, 0.1214, 0.1658, 0.1313, 0.1758, 0.1379, 0.1883, 0.147, 0.212, 0.1635, 0.2444, 0.175, 0.2805, 0.198, 0.3367, 0.2061, 0.3666, 0.2063, 0.3778, 0.2025, 0.419, 0.1945, 0.4838, 0.1899, 0.4938, 0.188, 0.505, 0.1821, 0.5162, 0.1733, 0.5265},
        tris = {0.1733, 0.5265, 0.1621, 0.5326, 0.1509, 0.5315, 0.1733, 0.5265, 0.1509, 0.5315, 0.1446, 0.5284, 0.1733, 0.5265, 0.1446, 0.5284, 0.1356, 0.5187, 0.1733, 0.5265, 0.1356, 0.5187, 0.133, 0.5112, 0.1733, 0.5265, 0.133, 0.5112, 0.1349, 0.4975, 0.1733, 0.5265, 0.1349, 0.4975, 0.1534, 0.4784, 0.1733, 0.5265, 0.1534, 0.4784, 0.1577, 0.4701, 0.1733, 0.5265, 0.1577, 0.4701, 0.1601, 0.4601, 0.1733, 0.5265, 0.1601, 0.4601, 0.1613, 0.4377, 0.1613, 0.4377, 0.1545, 0.4065, 0.1485, 0.3678, 0.1422, 0.3529, 0.1192, 0.3142, 0.111, 0.2943, 0.1422, 0.3529, 0.111, 0.2943, 0.1024, 0.2631, 0.1024, 0.2631, 0.0859, 0.2282, 0.0795, 0.2082, 0.1422, 0.3529, 0.1024, 0.2631, 0.0795, 0.2082, 0.1422, 0.3529, 0.0795, 0.2082, 0.0795, 0.1945, 0.1485, 0.3678, 0.1422, 0.3529, 0.0795, 0.1945, 0.1485, 0.3678, 0.0795, 0.1945, 0.0849, 0.1796, 0.1485, 0.3678, 0.0849, 0.1796, 0.0993, 0.1646, 0.1485, 0.3678, 0.0993, 0.1646, 0.106, 0.1616, 0.1485, 0.3678, 0.106, 0.1616, 0.1147, 0.1621, 0.1613, 0.4377, 0.1485, 0.3678, 0.1147, 0.1621, 0.1613, 0.4377, 0.1147, 0.1621, 0.1214, 0.1658, 0.1613, 0.4377, 0.1214, 0.1658, 0.1313, 0.1758, 0.1733, 0.5265, 0.1613, 0.4377, 0.1313, 0.1758, 0.1733, 0.5265, 0.1313, 0.1758, 0.1379, 0.1883, 0.1733, 0.5265, 0.1379, 0.1883, 0.147, 0.212, 0.1733, 0.5265, 0.147, 0.212, 0.1635, 0.2444, 0.1733, 0.5265, 0.1635, 0.2444, 0.175, 0.2805, 0.1733, 0.5265, 0.175, 0.2805, 0.198, 0.3367, 0.1733, 0.5265, 0.198, 0.3367, 0.2061, 0.3666, 0.1733, 0.5265, 0.2061, 0.3666, 0.2063, 0.3778, 0.1733, 0.5265, 0.2063, 0.3778, 0.2025, 0.419, 0.1733, 0.5265, 0.2025, 0.419, 0.1945, 0.4838, 0.1733, 0.5265, 0.1945, 0.4838, 0.1899, 0.4938, 0.1733, 0.5265, 0.1899, 0.4938, 0.188, 0.505, 0.188, 0.505, 0.1821, 0.5162, 0.1733, 0.5265},
    },
    rarm = {
        poly = {-0.1721, 0.5412, -0.1808, 0.5411, -0.1945, 0.5347, -0.202, 0.527, -0.2059, 0.5162, -0.2101, 0.4888, -0.2101, 0.3965, -0.2083, 0.3828, -0.2001, 0.3566, -0.1886, 0.3304, -0.1728, 0.3042, -0.1532, 0.2631, -0.1326, 0.2319, -0.1147, 0.2007, -0.1085, 0.1953, -0.1035, 0.1945, -0.0989, 0.1983, -0.098, 0.2045, -0.1038, 0.2369, -0.1131, 0.3092, -0.1164, 0.3229, -0.1216, 0.3342, -0.1419, 0.3616, -0.148, 0.3728, -0.1521, 0.3928, -0.1681, 0.4339, -0.1734, 0.4589, -0.1747, 0.4738, -0.1733, 0.4813, -0.166, 0.4938, -0.1564, 0.505, -0.154, 0.515, -0.1544, 0.5249, -0.1571, 0.5312, -0.1633, 0.5377},
        tris = {-0.1633, 0.5377, -0.1721, 0.5412, -0.1808, 0.5411, -0.1633, 0.5377, -0.1808, 0.5411, -0.1945, 0.5347, -0.1633, 0.5377, -0.1945, 0.5347, -0.202, 0.527, -0.1633, 0.5377, -0.202, 0.527, -0.2059, 0.5162, -0.1633, 0.5377, -0.2059, 0.5162, -0.2101, 0.4888, -0.1633, 0.5377, -0.2101, 0.4888, -0.2101, 0.3965, -0.1633, 0.5377, -0.2101, 0.3965, -0.2083, 0.3828, -0.1633, 0.5377, -0.2083, 0.3828, -0.2001, 0.3566, -0.2001, 0.3566, -0.1886, 0.3304, -0.1728, 0.3042, -0.1728, 0.3042, -0.1532, 0.2631, -0.1326, 0.2319, -0.2001, 0.3566, -0.1728, 0.3042, -0.1326, 0.2319, -0.2001, 0.3566, -0.1326, 0.2319, -0.1147, 0.2007, -0.2001, 0.3566, -0.1147, 0.2007, -0.1085, 0.1953, -0.2001, 0.3566, -0.1085, 0.1953, -0.1035, 0.1945, -0.2001, 0.3566, -0.1035, 0.1945, -0.0989, 0.1983, -0.2001, 0.3566, -0.0989, 0.1983, -0.098, 0.2045, -0.2001, 0.3566, -0.098, 0.2045, -0.1038, 0.2369, -0.2001, 0.3566, -0.1038, 0.2369, -0.1131, 0.3092, -0.2001, 0.3566, -0.1131, 0.3092, -0.1164, 0.3229, -0.2001, 0.3566, -0.1164, 0.3229, -0.1216, 0.3342, -0.2001, 0.3566, -0.1216, 0.3342, -0.1419, 0.3616, -0.2001, 0.3566, -0.1419, 0.3616, -0.148, 0.3728, -0.2001, 0.3566, -0.148, 0.3728, -0.1521, 0.3928, -0.2001, 0.3566, -0.1521, 0.3928, -0.1681, 0.4339, -0.2001, 0.3566, -0.1681, 0.4339, -0.1734, 0.4589, -0.2001, 0.3566, -0.1734, 0.4589, -0.1747, 0.4738, -0.1633, 0.5377, -0.2001, 0.3566, -0.1747, 0.4738, -0.1633, 0.5377, -0.1747, 0.4738, -0.1733, 0.4813, -0.1633, 0.5377, -0.1733, 0.4813, -0.166, 0.4938, -0.1633, 0.5377, -0.166, 0.4938, -0.1564, 0.505, -0.1633, 0.5377, -0.1564, 0.505, -0.154, 0.515, -0.1633, 0.5377, -0.154, 0.515, -0.1544, 0.5249, -0.1544, 0.5249, -0.1571, 0.5312, -0.1633, 0.5377},
    },
    lleg = {
        poly = {0.116, 1.0001, 0.0998, 0.9996, 0.0954, 0.995, 0.0926, 0.9888, 0.0918, 0.9776, 0.0991, 0.9239, 0.0988, 0.9127, 0.0936, 0.8828, 0.066, 0.7855, 0.0583, 0.7406, 0.0526, 0.7244, 0.0423, 0.7032, 0.0347, 0.692, 0.0256, 0.6721, 0.0189, 0.6484, 0, 0.5948, -0.003, 0.5711, -0.0068, 0.515, -0.0032, 0.4988, 0.0175, 0.4722, 0.0287, 0.4634, 0.0362, 0.4598, 0.0586, 0.4559, 0.0698, 0.4576, 0.0766, 0.4663, 0.0886, 0.5137, 0.1076, 0.6035, 0.1092, 0.6796, 0.1131, 0.712, 0.1276, 0.7594, 0.1301, 0.7743, 0.1291, 0.8616, 0.1304, 0.904, 0.1387, 0.9526, 0.1402, 0.9776, 0.1379, 0.9863, 0.1297, 0.9964, 0.1247, 0.999},
        tris = {0.1247, 0.999, 0.116, 1.0001, 0.0998, 0.9996, 0.1247, 0.999, 0.0998, 0.9996, 0.0954, 0.995, 0.1247, 0.999, 0.0954, 0.995, 0.0926, 0.9888, 0.1247, 0.999, 0.0926, 0.9888, 0.0918, 0.9776, 0.1247, 0.999, 0.0918, 0.9776, 0.0991, 0.9239, 0.1247, 0.999, 0.0991, 0.9239, 0.0988, 0.9127, 0.1247, 0.999, 0.0988, 0.9127, 0.0936, 0.8828, 0.0936, 0.8828, 0.066, 0.7855, 0.0583, 0.7406, 0.1247, 0.999, 0.0936, 0.8828, 0.0583, 0.7406, 0.0423, 0.7032, 0.0347, 0.692, 0.0256, 0.6721, 0.0423, 0.7032, 0.0256, 0.6721, 0.0189, 0.6484, 0.0526, 0.7244, 0.0423, 0.7032, 0.0189, 0.6484, 0.0526, 0.7244, 0.0189, 0.6484, 0, 0.5948, 0.0526, 0.7244, 0, 0.5948, -0.003, 0.5711, 0.0526, 0.7244, -0.003, 0.5711, -0.0068, 0.515, 0.0583, 0.7406, 0.0526, 0.7244, -0.0068, 0.515, 0.0583, 0.7406, -0.0068, 0.515, -0.0032, 0.4988, 0.1247, 0.999, 0.0583, 0.7406, -0.0032, 0.4988, 0.1247, 0.999, -0.0032, 0.4988, 0.0175, 0.4722, 0.1247, 0.999, 0.0175, 0.4722, 0.0287, 0.4634, 0.1247, 0.999, 0.0287, 0.4634, 0.0362, 0.4598, 0.1247, 0.999, 0.0362, 0.4598, 0.0586, 0.4559, 0.1247, 0.999, 0.0586, 0.4559, 0.0698, 0.4576, 0.1247, 0.999, 0.0698, 0.4576, 0.0766, 0.4663, 0.1247, 0.999, 0.0766, 0.4663, 0.0886, 0.5137, 0.0886, 0.5137, 0.1076, 0.6035, 0.1092, 0.6796, 0.1247, 0.999, 0.0886, 0.5137, 0.1092, 0.6796, 0.1247, 0.999, 0.1092, 0.6796, 0.1131, 0.712, 0.1247, 0.999, 0.1131, 0.712, 0.1276, 0.7594, 0.1247, 0.999, 0.1276, 0.7594, 0.1301, 0.7743, 0.1247, 0.999, 0.1301, 0.7743, 0.1291, 0.8616, 0.1247, 0.999, 0.1291, 0.8616, 0.1304, 0.904, 0.1247, 0.999, 0.1304, 0.904, 0.1387, 0.9526, 0.1247, 0.999, 0.1387, 0.9526, 0.1402, 0.9776, 0.1247, 0.999, 0.1402, 0.9776, 0.1379, 0.9863, 0.1379, 0.9863, 0.1297, 0.9964, 0.1247, 0.999},
    },
    rleg = {
        poly = {-0.1409, 0.9766, -0.1509, 0.9766, -0.1559, 0.974, -0.1608, 0.9667, -0.1614, 0.9589, -0.1588, 0.9501, -0.1421, 0.9264, -0.1337, 0.9065, -0.1292, 0.8878, -0.1315, 0.6608, -0.1266, 0.5948, -0.1278, 0.5574, -0.1252, 0.5249, -0.1185, 0.49, -0.1124, 0.4713, -0.106, 0.4647, -0.0998, 0.4611, -0.0873, 0.4596, -0.0648, 0.4636, -0.0574, 0.4668, -0.0444, 0.4788, -0.0373, 0.4888, -0.0296, 0.5025, -0.0259, 0.5162, -0.0257, 0.5586, -0.0308, 0.5848, -0.0462, 0.6284, -0.0557, 0.6721, -0.0702, 0.7107, -0.0741, 0.7344, -0.0745, 0.7868, -0.0798, 0.8155, -0.084, 0.8254, -0.0899, 0.8491, -0.0952, 0.8815, -0.0952, 0.8928, -0.0917, 0.9115, -0.0923, 0.9261, -0.0973, 0.9344, -0.1241, 0.9638, -0.1334, 0.9729},
        tris = {-0.1334, 0.9729, -0.1409, 0.9766, -0.1509, 0.9766, -0.1334, 0.9729, -0.1509, 0.9766, -0.1559, 0.974, -0.1334, 0.9729, -0.1559, 0.974, -0.1608, 0.9667, -0.1334, 0.9729, -0.1608, 0.9667, -0.1614, 0.9589, -0.1334, 0.9729, -0.1614, 0.9589, -0.1588, 0.9501, -0.1334, 0.9729, -0.1588, 0.9501, -0.1421, 0.9264, -0.1334, 0.9729, -0.1421, 0.9264, -0.1337, 0.9065, -0.1334, 0.9729, -0.1337, 0.9065, -0.1292, 0.8878, -0.1292, 0.8878, -0.1315, 0.6608, -0.1266, 0.5948, -0.1266, 0.5948, -0.1278, 0.5574, -0.1252, 0.5249, -0.1292, 0.8878, -0.1266, 0.5948, -0.1252, 0.5249, -0.1292, 0.8878, -0.1252, 0.5249, -0.1185, 0.49, -0.1292, 0.8878, -0.1185, 0.49, -0.1124, 0.4713, -0.1292, 0.8878, -0.1124, 0.4713, -0.106, 0.4647, -0.1334, 0.9729, -0.1292, 0.8878, -0.106, 0.4647, -0.1334, 0.9729, -0.106, 0.4647, -0.0998, 0.4611, -0.1334, 0.9729, -0.0998, 0.4611, -0.0873, 0.4596, -0.1334, 0.9729, -0.0873, 0.4596, -0.0648, 0.4636, -0.1334, 0.9729, -0.0648, 0.4636, -0.0574, 0.4668, -0.1334, 0.9729, -0.0574, 0.4668, -0.0444, 0.4788, -0.1334, 0.9729, -0.0444, 0.4788, -0.0373, 0.4888, -0.1334, 0.9729, -0.0373, 0.4888, -0.0296, 0.5025, -0.1334, 0.9729, -0.0296, 0.5025, -0.0259, 0.5162, -0.0259, 0.5162, -0.0257, 0.5586, -0.0308, 0.5848, -0.0259, 0.5162, -0.0308, 0.5848, -0.0462, 0.6284, -0.0259, 0.5162, -0.0462, 0.6284, -0.0557, 0.6721, -0.0259, 0.5162, -0.0557, 0.6721, -0.0702, 0.7107, -0.1334, 0.9729, -0.0259, 0.5162, -0.0702, 0.7107, -0.1334, 0.9729, -0.0702, 0.7107, -0.0741, 0.7344, -0.1334, 0.9729, -0.0741, 0.7344, -0.0745, 0.7868, -0.0745, 0.7868, -0.0798, 0.8155, -0.084, 0.8254, -0.1334, 0.9729, -0.0745, 0.7868, -0.084, 0.8254, -0.1334, 0.9729, -0.084, 0.8254, -0.0899, 0.8491, -0.1334, 0.9729, -0.0899, 0.8491, -0.0952, 0.8815, -0.1334, 0.9729, -0.0952, 0.8815, -0.0952, 0.8928, -0.1334, 0.9729, -0.0952, 0.8928, -0.0917, 0.9115, -0.1334, 0.9729, -0.0917, 0.9115, -0.0923, 0.9261, -0.1334, 0.9729, -0.0923, 0.9261, -0.0973, 0.9344, -0.0973, 0.9344, -0.1241, 0.9638, -0.1334, 0.9729},
    },
}

-- The dummy has no separate neck or pelvis: the neck counts as head, stomach and pelvis share the middle piece.
-- (the figure faces the viewer, so the subject's left side is on the viewer's right)
local MARKER_POS = {
    head = {0.002, 0.061},
    neck = {0, 0.127},
    chest = {0, 0.235},
    stomach = {-0.017, 0.37},
    pelvis = {-0.017, 0.44},
    larm = {0.151, 0.334},
    rarm = {-0.163, 0.372},
    lleg = {0.073, 0.62},
    rleg = {-0.093, 0.62},
}

-- the X sits in the middle of the lost part
local CROSS_POS = {head = {0.002, 0.061}, larm = {0.151, 0.345}, rarm = {-0.163, 0.365}, lleg = {0.073, 0.685}, rleg = {-0.093, 0.675}}

-- dark grey when unhurt, then slowly yellow > orange > red with the damage; a lost part is black
local SEV_COLOURS = {
    [0] = {36, 36, 38},
    [1] = {104, 94, 44},
    [2] = {196, 170, 42},
    [3] = {220, 124, 32},
    [4] = {212, 76, 30},
    [5] = {190, 32, 32},
}

local function SeverityColour(sev)
    local c = SEV_COLOURS[math.Clamp(math.floor(sev or 0), 0, 5)]
    return c[1], c[2], c[3]
end

local PART_ZONE = {head = "head", chest = "chest", belly = "belly", larm = "larm", rarm = "rarm", lleg = "lleg", rleg = "rleg"}
local PART_ORDER = {"lleg", "rleg", "larm", "rarm", "belly", "chest", "head"}

local function DrawFigure(x, y, w, H, report, sevByZone, lostSet)
    local cx = x + w / 2
    local top = y

    local function sevOf(zone)
        if zone == "head" then return math.max(sevByZone.head or 0, sevByZone.neck or 0) end
        if zone == "belly" then return math.max(sevByZone.stomach or 0, sevByZone.pelvis or 0) end
        return sevByZone[zone] or 0
    end

    local function part(name)
        local def = DUMMY[name]
        local zone = PART_ZONE[name]
        local lost = lostSet[zone]
        draw.NoTexture()

        -- fill: grey > yellow > orange > red with the damage, black when the part is gone
        do
            if lost then
                surface.SetDrawColor(0, 0, 0, 255)
            else
                local r, g, b = SeverityColour(sevOf(zone))
                surface.SetDrawColor(r, g, b, 255)
            end
            local t = def.tris
            for i = 1, #t, 6 do
                Poly({
                    {x = cx + t[i] * H, y = top + t[i + 1] * H},
                    {x = cx + t[i + 2] * H, y = top + t[i + 3] * H},
                    {x = cx + t[i + 4] * H, y = top + t[i + 5] * H},
                })
            end
        end

        -- outline with a soft glow
        local p = def.poly
        local n = #p / 2
        for pass = 1, 2 do
            if pass == 1 then
                surface.SetDrawColor(150, 150, 156, lost and 30 or 28)
            else
                surface.SetDrawColor(165, 165, 171, lost and 120 or 235)
            end
            local o = pass == 1 and 2 or 0
            for i = 0, n - 1 do
                local j = (i + 1) % n
                local x1, y1 = cx + p[i * 2 + 1] * H, top + p[i * 2 + 2] * H
                local x2, y2 = cx + p[j * 2 + 1] * H, top + p[j * 2 + 2] * H
                if pass == 1 then
                    surface.DrawLine(x1 - o, y1, x2 - o, y2)
                    surface.DrawLine(x1 + o, y1, x2 + o, y2)
                else
                    surface.DrawLine(x1, y1, x2, y2)
                    surface.DrawLine(x1 + 1, y1, x2 + 1, y2)
                end
            end
        end
    end

    for _, name in ipairs(PART_ORDER) do part(name) end

    -- amputation crosses
    for key, spot in pairs(CROSS_POS) do
        if lostSet[key] then
            local px, py = cx + spot[1] * H, top + spot[2] * H
            local s = S(10)
            surface.SetDrawColor(235, 235, 240, 255)
            for off = -1, 1 do
                surface.DrawLine(px - s + off, py - s, px + s + off, py + s)
                surface.DrawLine(px - s + off, py + s, px + s + off, py - s)
            end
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

local function DrawReport(w, h, report, panel)
    -- ---- header ----
    Text("AUTOPSY REPORT", "ZC_AR_Title", 0, S(4), col_text)
    Text("POST MORTEM EXAMINATION", "ZC_AR_Sub", 0, S(52), col_label) -- right under the title, same left edge as the "A"

    local metaY = S(80)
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
    local sx, sy = w - stampW - S(70), S(48)
    -- tilted: the model matrix works on the position on the SCREEN (the panel's offset is already in the
    -- vertices), so the pivot - the middle of the stamp - has to be given in screen position as well, in both
    -- translations, or the stamp is thrown off to the side
    local px, py = panel:LocalToScreen(0, 0)
    local pivotX, pivotY = px + sx + stampW / 2, py + sy + stampH / 2
    local m = Matrix()
    m:Translate(Vector(pivotX, pivotY, 0))
    m:Rotate(Angle(0, -6, 0))
    m:Translate(Vector(-pivotX, -pivotY, 0))
    local tilt = cvTilt:GetBool()
    if tilt then cam.PushModelMatrix(m, true) end
    Outline(sx, sy, stampW, stampH, col_stamp_line, S(3))
    Outline(sx + S(7), sy + S(7), stampW - S(14), stampH - S(14), col_box_dim, 1)
    Text("DECEASED", "ZC_AR_Stamp", sx + stampW / 2, sy + stampH / 2, col_stamp, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    if tilt then cam.PopModelMatrix() end

    Box(0, S(132), w, 1, col_line)

    -- ---- figure column ----
    local leftW = S(380)
    local bodyTop = S(152)
    local sevByZone = {}
    for _, f in ipairs(report.findings or {}) do
        sevByZone[f.zone] = math.max(sevByZone[f.zone] or 0, f.sev or 0)
    end
    local lostSet = {}
    for _, name in ipairs(report.lost or {}) do
        if name == "Left arm" then lostSet.larm = true
        elseif name == "Right arm" then lostSet.rarm = true
        elseif name == "Left leg" then lostSet.lleg = true
        elseif name == "Right leg" then lostSet.rleg = true
        elseif name == "Head" then lostSet.head = true end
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

    -- the timeline sits along the bottom; the examination box ends just above its separator line
    local tlY = h - S(112)
    local examBottom = tlY - S(28)

    -- findings (fewer rows when the examination needs the room)
    local fy = cardsY + S(112)
    SectionTitle(rx, fy, rw, "FINDINGS")
    local rowY = fy + S(36)
    local findings = report.findings or {}
    local hasDisloc = #(report.dislocated or {}) > 0

    local rows = math.min(#findings, 8)
    local function Below(r)
        local ly = math.max(rowY + r * S(30), rowY + S(32)) + S(14)
        local ty = ly + S(38)
        local info = ty + S(44) + (hasDisloc and S(22) or 0) + S(24)
        return ly, ty, info
    end
    local ly, ty, examTop = Below(rows)
    while rows > 2 and (examBottom - examTop) < S(100) do
        rows = rows - 1
        ly, ty, examTop = Below(rows)
    end

    if #findings == 0 then
        Text("No significant injuries recorded.", "ZC_AR_Text", rx, rowY, col_dim)
    end
    for i, f in ipairs(findings) do
        if i > rows then break end
        local ry = rowY + (i - 1) * S(30)
        Box(rx, ry, S(24), S(24), col_white)
        Text(tostring(f.n or i), "ZC_AR_Num", rx + S(12), ry + S(12), col_ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        Text(FitText(f.label, "ZC_AR_Text", rw - S(300)), "ZC_AR_Text", rx + S(38), ry + S(2), col_text)
        Text(ZONE_LABELS[f.zone] or f.zone or "", "ZC_AR_Small", rx + rw - S(150), ry + S(4), col_dim, TEXT_ALIGN_RIGHT)
        Squares(rx + rw - S(5 * 13 + 4 * 5), ry + S(5), f.sev or 0)
    end
    if #findings > rows then
        Text("+ " .. (#findings - rows) .. " more", "ZC_AR_Small", rx + S(38), rowY + rows * S(30) - S(2), col_dim)
    end

    -- limbs lost / last words, side by side
    local colW = math.floor((rw - S(30)) / 2)

    SectionTitle(rx, ly, colW, "LIMBS LOST")
    local lostText = (#(report.lost or {}) > 0) and table.concat(report.lost, ", ") or "NONE"
    surface.SetFont("ZC_AR_Label")
    local lw = math.min(colW, surface.GetTextSize(lostText) + S(26))
    Box(rx, ty, lw, S(30), col_card)
    Outline(rx, ty, lw, S(30), col_figline)
    Text(FitText(lostText, "ZC_AR_Label", colW - S(20)), "ZC_AR_Label", rx + S(13), ty + S(15), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    Text("Hits taken: " .. tostring(report.hits or 0), "ZC_AR_Small", rx, ty + S(44), col_dim)
    if hasDisloc then
        Text("Dislocated: " .. table.concat(report.dislocated, ", "), "ZC_AR_Small", rx, ty + S(66), col_dim)
    end

    local tx = rx + colW + S(30)
    SectionTitle(tx, ly, colW, "LAST THOUGHT")
    local words = report.words and ("\"" .. report.words .. "\"") or "(said nothing)"
    Box(tx, ly + S(38), S(3), S(30), col_white)
    Text(FitText(words, "ZC_AR_Quote", colW - S(20)), "ZC_AR_Quote", tx + S(16), ly + S(53), report.words and col_text or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    -- observations: short bullet points about what the injuries say happened
    local exH = examBottom - examTop
    if exH >= S(60) then
        Box(rx, examTop, rw, exH, col_card)
        Outline(rx, examTop, rw, exH, col_figline)
        Text("OBSERVATIONS", "ZC_AR_Label", rx + S(16), examTop + S(10), col_label)

        local lineH = S(22)
        local textY = examTop + S(36)
        local maxLines = math.floor((examBottom - S(10) - textY) / lineH)
        local notes = report.exam
        if not istable(notes) or #notes == 0 then notes = {"No observations on file"} end

        local used = 0
        for _, note in ipairs(notes) do
            local lines = WrapText(note, "ZC_AR_Text", rw - S(32) - S(22))
            if used + #lines > maxLines then break end
            Box(rx + S(16), textY + used * lineH + S(8), S(6), S(6), col_white)
            for i, l in ipairs(lines) do
                Text(l, "ZC_AR_Text", rx + S(16) + S(22), textY + (used + i - 1) * lineH, col_text)
            end
            used = used + #lines
        end
    end

    -- timeline of death, full width along the bottom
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
        DrawReport(w, h, report, self)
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
