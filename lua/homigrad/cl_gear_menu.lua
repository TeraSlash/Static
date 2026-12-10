-- "Gear": ONE radial menu entry that holds the old "Drop Equipment" and "Drop Ammo" menus as two sections of one
-- window, plus a carried-weight bar along the bottom.
--   * left section  EQUIPMENT: worn armor / flashlight / sling / brass knuckles - LMB drops the piece
--   * right section AMMO:      LMB drops "count" rounds of the type, RMB drops all of it (the Count slider sets "count")
--   * bottom        WEIGHT:    the same weight the movement code uses (hg.CalculateWeight: weapons + ammo + armor mass);
--                              speed follows 1 / (weight / 140 + 1). 140 is only a recommended maximum - there is no hard cap,
--                              you just keep getting slower.
-- Console command: hg_gearmenu (opens / closes it). The old "Drop Equipment" / "Drop Ammo" radial entries are replaced
-- by "Gear" (they come back by themselves if this file is not loaded; hg_get_equipment and hg_ammomenu still work).
--
-- The server limits drops (2 per second, repeated spam is a ban), so every drop starts a short cooldown here.

if SERVER then return end

hg = hg or {}
hg.GearMenu = hg.GearMenu or {}

local RECOMMENDED_MAX = 140     -- the number hg.CalculateWeight(ply, 140) is called with
local NO_PENALTY = 15.6         -- weightmul stays above 0.9 (no slowdown at all) below this weight
local HEAVY = 70
local DROP_COOLDOWN = 0.7

-- ---------------------------------------------------------------------------------------------
-- look (the radial menu's own: translucent dark panels with a white wash, white outlines with cut corners, a thin
-- accent line inside the edge, small numbers, Lora, the crosshair as the mouse)
-- ---------------------------------------------------------------------------------------------
local function S(n)
    return math.floor(n * ScrH() / 1080 + 0.5)
end

local function CreateFonts()
    local function make(name, size, weight, font)
        surface.CreateFont(name, { font = font or "Lora", size = S(size), weight = weight, antialias = true, extended = true })
    end
    -- (Lora is the radial menu's font)
    make("ZC_Gear_Title", 44, 700)
    make("ZC_Gear_Sect", 22, 700)
    make("ZC_Gear_Name", 22, 600)
    make("ZC_Gear_Small", 14, 600)
    make("ZC_Gear_Label", 15, 600)
    make("ZC_Gear_Num", 18, 700)
    make("ZC_Gear_Big", 30, 700)
    make("ZC_Gear_Status", 26, 700)
end
CreateFonts()
hook.Add("OnScreenSizeChanged", "Static_GearFonts", CreateFonts)

local col_text = Color(245, 245, 245)
local col_dim = Color(175, 175, 180)
local col_faint = Color(255, 255, 255, 40)
local col_line = Color(255, 255, 255, 190)
local col_line_hi = Color(255, 255, 255, 255)

local function Chamfer(x, y, w, h, c)
    return {
        { x = x + c, y = y }, { x = x + w - c, y = y }, { x = x + w, y = y + c }, { x = x + w, y = y + h - c },
        { x = x + w - c, y = y + h }, { x = x + c, y = y + h }, { x = x, y = y + h - c }, { x = x, y = y + c },
    }
end

local function Poly(pts)
    surface.DrawPoly(pts)
    local rev = {}
    for i = #pts, 1, -1 do rev[#rev + 1] = pts[i] end
    surface.DrawPoly(rev) -- (both windings: a convex poly only shows with the right one)
end

-- a line of a given thickness (a quad, like the radial menu's lines)
local function ThickLine(x1, y1, x2, y2, th)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then return end
    local nx, ny = -dy / len * th * 0.5, dx / len * th * 0.5
    Poly({ { x = x1 + nx, y = y1 + ny }, { x = x2 + nx, y = y2 + ny }, { x = x2 - nx, y = y2 - ny }, { x = x1 - nx, y = y1 - ny } })
end

-- one panel, drawn like a segment of the radial menu: a dark base, a white wash that grows with `sel` (0..1, hover),
-- a white outline with cut corners and (unless `plain`) a thin accent line just inside the top edge
-- The outline and fill of a panel only depend on its size (and the outline thickness), so the polygons are built once
-- and reused every frame instead of being rebuilt for every panel on every frame.
local panelCache, panelCacheCount = {}, 0

local function Reversed(pts)
    local rev = {}
    for i = #pts, 1, -1 do rev[#rev + 1] = pts[i] end
    return rev
end

local function PanelShape(x, y, w, h, c, th, i)
    local key = x .. ":" .. y .. ":" .. w .. ":" .. h .. ":" .. c .. ":" .. th
    local shape = panelCache[key]
    if shape then return shape end

    if panelCacheCount > 400 then panelCache, panelCacheCount = {}, 0 end
    local fill = Chamfer(x + i, y + i, w - i * 2, h - i * 2, c)
    shape = {fill = fill, fillRev = Reversed(fill), lines = {}}
    for n = 1, #fill do
        local a, b = fill[n], fill[n % #fill + 1]
        local dx, dy = b.x - a.x, b.y - a.y
        local len = math.sqrt(dx * dx + dy * dy)
        if len >= 0.01 then
            local nx, ny = -dy / len * th * 0.5, dx / len * th * 0.5
            local quad = { { x = a.x + nx, y = a.y + ny }, { x = b.x + nx, y = b.y + ny }, { x = b.x - nx, y = b.y - ny }, { x = a.x - nx, y = a.y - ny } }
            shape.lines[#shape.lines + 1] = quad
            shape.lines[#shape.lines + 1] = Reversed(quad)
        end
    end
    panelCache[key] = shape
    panelCacheCount = panelCacheCount + 1
    return shape
end

local function DrawPanel(x, y, w, h, c, sel, plain, fade)
    sel = sel or 0
    fade = fade or 1 -- (multiplies every alpha: lets a panel fade in softly)
    local th = math.max(1.5, Lerp(sel, 2.2, 3.6) * ScrH() / 1080)
    th = math.floor(th * 8 + 0.5) / 8 -- (steps of 1/8 px: the shapes can be reused while a hover fades)
    local i = math.ceil(th / 2) + 1 -- (the outline is drawn this far inside, so nothing on the very edge gets clipped)

    draw.NoTexture()
    local shape = PanelShape(x, y, w, h, c, th, i)
    surface.SetDrawColor(0, 0, 0, 170 * fade)
    surface.DrawPoly(shape.fill)
    surface.DrawPoly(shape.fillRev)
    surface.SetDrawColor(255, 255, 255, Lerp(sel, 12, 52) * fade)
    surface.DrawPoly(shape.fill)
    surface.DrawPoly(shape.fillRev)

    surface.SetDrawColor(255, 255, 255, Lerp(sel, 190, 255) * fade)
    local lines = shape.lines
    for n = 1, #lines do surface.DrawPoly(lines[n]) end

    if not plain then
        surface.SetDrawColor(255, 255, 255, Lerp(sel, 90, 230) * fade)
        local inset = S(40)
        ThickLine(x + inset, y + S(12), x + w - inset, y + S(12), math.max(1, 1.8 * ScrH() / 1080))
    end
end

-- (results are remembered: a cut-down name used to be measured letter by letter on every frame)
local fitCache = {}
local function FitText(text, font, maxW)
    text = tostring(text or "")
    local byFont = fitCache[font]
    if not byFont then byFont = {} fitCache[font] = byFont end
    local byWidth = byFont[maxW]
    if not byWidth then byWidth = {n = 0, map = {}} byFont[maxW] = byWidth end
    local hit = byWidth.map[text]
    if hit then return hit end

    local shown = text
    surface.SetFont(font)
    if surface.GetTextSize(shown) > maxW then
        while #shown > 1 and surface.GetTextSize(shown .. "...") > maxW do
            shown = string.sub(shown, 1, #shown - 1)
        end
        shown = shown .. "..."
    end
    if byWidth.n >= 300 then byWidth.map, byWidth.n = {}, 0 end
    byWidth.map[text] = shown
    byWidth.n = byWidth.n + 1
    return shown
end

-- sizes / fonts change with the screen size: forget what was measured and built
hook.Add("OnScreenSizeChanged", "Static_GearCaches", function()
    fitCache = {}
    panelCache, panelCacheCount = {}, 0
end)

local function Text(str, font, x, y, color, ax, ay)
    draw.SimpleText(str, font, x, y, color, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

-- the radial menu's crosshair: a small cross around a diamond, drawn where the mouse is
local function DrawCrosshair(mx, my, alpha)
    surface.SetDrawColor(255, 255, 255, 235 * alpha)
    local near, far, t = S(7), S(20), math.max(2, S(2))
    surface.DrawRect(mx + near, my - t / 2, far - near, t)
    surface.DrawRect(mx - far, my - t / 2, far - near, t)
    surface.DrawRect(mx - t / 2, my + near, t, far - near)
    surface.DrawRect(mx - t / 2, my - far, t, far - near)
    draw.NoTexture()
    local r = S(4)
    local dia = { { x = mx, y = my - r }, { x = mx + r, y = my }, { x = mx, y = my + r }, { x = mx - r, y = my } }
    surface.DrawPoly(dia)
    surface.DrawPoly({ dia[4], dia[3], dia[2], dia[1] })
end

-- every panel of the menu gets the invisible mouse (the crosshair is the mouse here)
local function BlankCursor(panel)
    if not IsValid(panel) then return end
    panel:SetCursor("blank")
    for _, child in ipairs(panel:GetChildren()) do BlankCursor(child) end
end

local iconCache = {}
local function IconMaterial(path)
    if not path then return nil end
    if iconCache[path] == nil then
        local mat = Material(path)
        iconCache[path] = (mat and not mat:IsError()) and mat or false
    end
    return iconCache[path] or nil
end

-- ---------------------------------------------------------------------------------------------
-- data
-- ---------------------------------------------------------------------------------------------
local INVENTORY_ITEMS = {
    { key = "hg_flashlight", name = "Flashlight", slot = "Item" },
    { key = "hg_sling", name = "Sling", slot = "Item" },
    { key = "hg_brassknuckles", name = "Brass Knuckles", slot = "Item" },
}

local function GetEquipment()
    local ply = LocalPlayer()
    local out = {}

    local worn = ply:GetNetVar("Armor", {})
    if not istable(worn) or table.Count(worn) == 0 then worn = ply.armors end
    for placement, att in pairs(istable(worn) and worn or {}) do
        if isstring(att) and att ~= "" then
            local data = hg.armor and hg.armor[placement] and hg.armor[placement][att]
            out[#out + 1] = {
                key = att,
                name = (hg.armorNames and hg.armorNames[att]) or string.NiceName(att),
                slot = string.upper(tostring(placement)),
                protection = data and data.protection or 0,
                mass = data and data.mass or 1,
                icon = hg.armorIcons and hg.armorIcons[att],
                armor = true,
            }
        end
    end

    table.sort(out, function(a, b) return a.slot < b.slot end)

    local weapons = (ply:GetNetVar("Inventory", {}) or {})["Weapons"] or {}
    for _, item in ipairs(INVENTORY_ITEMS) do
        if weapons[item.key] then
            out[#out + 1] = { key = item.key, name = item.name, slot = string.upper(item.slot), mass = 1 }
        end
    end

    return out
end

local function GetAmmo()
    local out = {}
    for id, count in pairs(LocalPlayer():GetAmmo()) do
        if count > 0 then
            out[#out + 1] = {
                id = id,
                name = game.GetAmmoName(id) or ("Ammo " .. id),
                count = count,
                weight = (game.GetAmmoForce(id) * count) / 1500,
            }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- the same sum hg.CalculateWeight makes, split into its three parts
local function CalcWeight()
    local ply = LocalPlayer()

    local weapons = 0
    for _, wep in ipairs(ply:GetWeapons()) do weapons = weapons + (wep.weight or 1) end
    weapons = math.max(weapons - 1, 0)

    local equipment, ammo = 0, 0
    if not ply:GetNWBool("RealishNoLoadoutWeight", false) then
        for id, count in pairs(ply:GetAmmo()) do ammo = ammo + (game.GetAmmoForce(id) * count) / 1500 end
        for placement, arm in pairs(ply:GetNetVar("Armor", {}) or {}) do
            local data = hg.armor and hg.armor[placement] and hg.armor[placement][arm]
            equipment = equipment + ((data and data.mass) or 1)
        end
    end

    local total = weapons + equipment + ammo
    local weightmul = 1 / (total / RECOMMENDED_MAX + 1)
    local speed = math.max(weightmul > 0.9 and 1 or weightmul / 0.9, 0.1)

    return total, equipment, ammo, weapons, speed
end

local function Signature()
    local parts = {}
    for _, item in ipairs(GetEquipment()) do parts[#parts + 1] = item.key end
    for _, item in ipairs(GetAmmo()) do parts[#parts + 1] = item.id .. ":" .. item.count end
    return table.concat(parts, ",")
end

-- ---------------------------------------------------------------------------------------------
-- the menu
-- ---------------------------------------------------------------------------------------------
local nextDrop = 0
local function CanDrop()
    if CurTime() < nextDrop then return false end
    nextDrop = CurTime() + DROP_COOLDOWN
    return true
end

local function StyleScroll(scroll)
    local sbar = scroll:GetVBar()
    sbar:SetHideButtons(true)
    sbar:SetWide(S(6))
    function sbar:Paint(w, h) surface.SetDrawColor(255, 255, 255, 20) surface.DrawRect(w / 2 - 1, 0, 2, h) end
    function sbar.btnGrip:Paint(w, h) surface.SetDrawColor(255, 255, 255, 170) surface.DrawRect(w / 2 - 1, 0, 2, h) end
end

local function AddEquipmentRow(scroll, index, item)
    local row = vgui.Create("DButton")
    row:SetText("")
    row:Dock(TOP)
    row:DockMargin(0, 0, S(6), S(8))
    row:SetTall(S(70))
    scroll:AddItem(row)

    function row:Paint(w, h)
        local hov = self:IsHovered()
        self.sel = Lerp(math.min(FrameTime() * 12, 1), self.sel or 0, hov and 1 or 0)
        if self.sel > 0.02 then
            DrawPanel(0, 0, w, h, S(10), 0.15, true, self.sel * 0.75)
        else
            surface.SetDrawColor(255, 255, 255, 36)
            surface.DrawRect(S(8), h - 1, w - S(16), 1)
        end
        if hov then
            draw.NoTexture()
            surface.SetDrawColor(255, 255, 255, 255)
            local m = h / 2
            local tri = { { x = 0, y = m - S(6) }, { x = S(9), y = m }, { x = 0, y = m + S(6) } }
            surface.DrawPoly(tri)
            surface.DrawPoly({ tri[3], tri[2], tri[1] })
        end

        Text(string.format("%02d", index), "ZC_Gear_Small", S(24), h / 2, Color(255, 255, 255, Lerp(self.sel, 110, 240)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        -- (the item's own icon when it has one - nothing drawn up for the ones that do not)
        local iconSize = h - S(22)
        local iconX = S(62)
        local textX = S(64)
        local mat = IconMaterial(item.icon)
        if mat then
            surface.SetDrawColor(255, 255, 255, 235)
            surface.SetMaterial(mat)
            surface.DrawTexturedRect(iconX, (h - iconSize) / 2, iconSize, iconSize)
            textX = iconX + iconSize + S(14)
        end
        local rightW = S(210)
        Text(FitText(item.name, "ZC_Gear_Name", w - textX - rightW), "ZC_Gear_Name", textX, h / 2 - S(2), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        surface.SetDrawColor(255, 255, 255, hov and 255 or 110)
        surface.DrawRect(textX, h / 2 + S(3), S(46), 2)
        Text(item.slot, "ZC_Gear_Small", textX, h / 2 + S(9), col_dim)

        -- weight and (armor) protection, right side
        Text(string.format("%.1f", item.mass or 0), "ZC_Gear_Num", w - S(16), h / 2, col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        if item.armor then
            Text(string.format("%.1f", item.protection or 0), "ZC_Gear_Num", w - S(74), h / 2, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            local lit = math.Clamp(math.Round((item.protection or 0) / 13.2 * 10), 0, 10)
            for t = 0, 9 do
                surface.SetDrawColor(255, 255, 255, t < lit and 240 or 45)
                surface.DrawRect(w - S(190) + t * S(6), h / 2 - S(8), S(3), S(16))
            end
        end
    end

    function row:DoClick()
        if not CanDrop() then return end
        RunConsoleCommand("hg_drop_equipment", item.key)
    end

    return row
end

local function AddAmmoRow(scroll, index, item, menu)
    local row = vgui.Create("DButton")
    row:SetText("")
    row:Dock(TOP)
    row:DockMargin(0, 0, S(6), S(8))
    row:SetTall(S(70))
    scroll:AddItem(row)

    function row:Paint(w, h)
        local hov = self:IsHovered()
        self.sel = Lerp(math.min(FrameTime() * 12, 1), self.sel or 0, hov and 1 or 0)
        if self.sel > 0.02 then
            DrawPanel(0, 0, w, h, S(10), 0.15, true, self.sel * 0.75)
        else
            surface.SetDrawColor(255, 255, 255, 36)
            surface.DrawRect(S(8), h - 1, w - S(16), 1)
        end
        if hov then
            draw.NoTexture()
            surface.SetDrawColor(255, 255, 255, 255)
            local m = h / 2
            local tri = { { x = 0, y = m - S(6) }, { x = S(9), y = m }, { x = 0, y = m + S(6) } }
            surface.DrawPoly(tri)
            surface.DrawPoly({ tri[3], tri[2], tri[1] })
        end

        Text(string.format("%02d", index), "ZC_Gear_Small", S(24), h / 2, Color(255, 255, 255, Lerp(self.sel, 110, 240)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local textX = S(64)
        Text(FitText(item.name, "ZC_Gear_Name", w - textX - S(210)), "ZC_Gear_Name", textX, h / 2 - S(2), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        surface.SetDrawColor(255, 255, 255, hov and 255 or 110)
        surface.DrawRect(textX, h / 2 + S(3), S(46), 2)
        Text("AMMUNITION", "ZC_Gear_Small", textX, h / 2 + S(9), col_dim)

        Text(string.format("%.1f", item.weight), "ZC_Gear_Num", w - S(16), h / 2, col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        Text(tostring(item.count), "ZC_Gear_Big", w - S(78), h / 2 - S(4), col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        Text("ROUNDS", "ZC_Gear_Small", w - S(78), h / 2 + S(14), col_dim, TEXT_ALIGN_RIGHT)
    end

    function row:DoClick()
        if not CanDrop() then return end
        net.Start("drop_ammo")
            net.WriteFloat(item.id)
            net.WriteFloat(math.min(menu.dropCount, item.count))
        net.SendToServer()
    end

    function row:DoRightClick()
        if not CanDrop() then return end
        net.Start("drop_ammo")
            net.WriteFloat(item.id)
            net.WriteFloat(item.count)
        net.SendToServer()
    end

    return row
end

local function StatusOf(total)
    if total < NO_PENALTY then return "LIGHT" end
    if total < HEAVY then return "LOADED" end
    if total < RECOMMENDED_MAX then return "HEAVY" end
    return "OVERLOADED"
end

local function PaintWeight(self, w, h)
    DrawPanel(0, 0, w, h, S(14), 0)

    local total, equipment, ammo, weapons, speed = CalcWeight()
    local pad = S(26)

    Text("CARRIED WEIGHT", "ZC_Gear_Label", pad, S(20), col_dim)
    surface.SetFont("ZC_Gear_Label")
    local lw = surface.GetTextSize("CARRIED WEIGHT") + S(16)
    Text(string.format("%.1f", total), "ZC_Gear_Num", pad + lw, S(18), col_text)
    surface.SetFont("ZC_Gear_Num")
    local nw = surface.GetTextSize(string.format("%.1f", total)) + S(8)
    Text(string.format("/ %d   -   equipment %.1f   -   ammo %.1f   -   weapons %.1f", RECOMMENDED_MAX, equipment, ammo, weapons), "ZC_Gear_Label", pad + lw + nw, S(20), col_dim)

    Text(string.format("SPEED %d%%", math.Round(speed * 100)), "ZC_Gear_Label", w - pad, S(20), col_dim, TEXT_ALIGN_RIGHT)

    -- the ticked scale (0 .. recommended max)
    local x0, x1 = pad, w - pad
    local sw = x1 - x0
    local y = S(78)
    local function X(weight) return x0 + math.Clamp(weight / RECOMMENDED_MAX, 0, 1) * sw end

    surface.SetDrawColor(255, 255, 255, 110)
    surface.DrawRect(x0, y, sw, 1)
    for wt = 0, RECOMMENDED_MAX, 5 do
        local major = wt % 20 == 0
        surface.SetDrawColor(255, 255, 255, major and 130 or 60)
        surface.DrawRect(X(wt), y - (major and S(14) or S(7)), 1, major and S(14) or S(7))
    end

    -- filled part
    local fx = X(total)
    surface.SetDrawColor(255, 255, 255, 235)
    for px = x0, fx - 1, S(5) do
        surface.DrawRect(px, y - S(4), 2, S(7))
    end

    -- pointer
    draw.NoTexture()
    local tri = { { x = fx - S(8), y = y - S(26) }, { x = fx + S(8), y = y - S(26) }, { x = fx, y = y - S(13) } }
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawPoly(tri)
    surface.DrawPoly({ tri[3], tri[2], tri[1] })

    -- markers
    local function Marker(weight, label, align, bright)
        local mx = X(weight)
        surface.SetDrawColor(255, 255, 255, bright and 255 or 160)
        surface.DrawRect(mx, y, 1, S(18))
        Text(label, "ZC_Gear_Small", mx, y + S(22), bright and col_text or col_dim, align)
    end
    Marker(NO_PENALTY, "NO PENALTY - 15.6", TEXT_ALIGN_CENTER)
    Marker(HEAVY, "HEAVY - 70", TEXT_ALIGN_CENTER)
    Marker(RECOMMENDED_MAX, "RECOMMENDED MAX - 140", TEXT_ALIGN_RIGHT, true)
end

local function Open()
    if IsValid(hg.GearMenu.Panel) then
        hg.GearMenu.Panel:Close()
        return
    end

    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end

    local W = math.min(ScrW() - S(60), S(1180))
    local H = math.min(ScrH() - S(40), S(800))
    local pad = S(30)

    local menu = vgui.Create("DPanel")
    hg.GearMenu.Panel = menu
    menu:SetSize(W, H)
    menu:Center()
    menu:MakePopup()
    menu:SetKeyboardInputEnabled(false)
    menu:SetAlpha(0)
    menu:AlphaTo(255, 0.18, 0)
    menu.dropCount = 10

    -- a see-through layer behind the menu (clicking outside the menu closes it, and the mouse stays invisible there too)
    local backdrop = vgui.Create("DPanel")
    backdrop:SetPos(0, 0)
    backdrop:SetSize(ScrW(), ScrH())
    backdrop:MakePopup()
    backdrop:SetKeyboardInputEnabled(false)
    backdrop:SetAlpha(0)
    backdrop:AlphaTo(255, 0.18, 0)
    backdrop:SetCursor("blank")
    function backdrop:Paint(w, h) surface.SetDrawColor(0, 0, 0, 90) surface.DrawRect(0, 0, w, h) end
    function backdrop:OnMousePressed() if IsValid(menu) then menu:Close() end end
    backdrop:MoveToBack()
    menu:MoveToFront()

    -- the crosshair, above everything and not taking any clicks
    local crosshair = vgui.Create("DPanel")
    crosshair:SetPos(0, 0)
    crosshair:SetSize(ScrW(), ScrH())
    crosshair:MakePopup()
    crosshair:SetKeyboardInputEnabled(false)
    crosshair:SetMouseInputEnabled(false)
    crosshair:SetCursor("blank")
    function crosshair:Paint()
        local mx, my = input.GetCursorPos()
        DrawCrosshair(mx, my, IsValid(menu) and menu:GetAlpha() / 255 or 1)
    end
    crosshair:MoveToFront()
    menu.layers = { backdrop, crosshair }

    function menu:Paint(w, h)
        -- (no window box: like the radial menu, the panels float over the game)
        Text("EQUIPMENT & AMMO", "ZC_Gear_Small", pad + S(4), S(16), col_dim)
        Text("Gear", "ZC_Gear_Title", pad, S(30), col_text)
    end

    -- close button (x)
    local close = vgui.Create("DButton", menu)
    close:SetText("")
    close:SetSize(S(46), S(46))
    close:SetPos(W - pad - S(46), S(26))
    function close:Paint(w, h)
        self.sel = Lerp(math.min(FrameTime() * 12, 1), self.sel or 0, self:IsHovered() and 1 or 0)
        DrawPanel(0, 0, w, h, S(8), self.sel, true)
        local m = S(9)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawLine(m + 4, m + 4, w - m - 4, h - m - 4)
        surface.DrawLine(m + 5, m + 4, w - m - 3, h - m - 4)
        surface.DrawLine(w - m - 4, m + 4, m + 4, h - m - 4)
        surface.DrawLine(w - m - 3, m + 4, m + 5, h - m - 4)
    end
    function close:DoClick() menu:Close() end

    -- the two sections
    local colTop = S(104)
    local weightH = S(118)
    local colH = H - colTop - weightH - S(24) - pad
    local gap = S(26)
    local colW = (W - pad * 2 - gap) / 2

    local function MakeColumn(x, title, num)
        local col = vgui.Create("DPanel", menu)
        col:SetPos(x, colTop)
        col:SetSize(colW, colH)
        col.title = title
        col.num = num
        col.rightText = ""
        function col:Paint(w, h)
            DrawPanel(0, 0, w, h, S(16), 0) -- (a section does not light up when the mouse is over it, only its rows do)
            Text(self.num, "ZC_Gear_Small", S(26), S(32), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            Text(self.title, "ZC_Gear_Sect", S(26) + S(32), S(32), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            Text(self.rightText, "ZC_Gear_Label", w - S(26), S(34), col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
        local scroll = vgui.Create("DScrollPanel", col)
        scroll:SetPos(S(18), S(62))
        scroll:SetSize(colW - S(36), colH - S(62) - S(52))
        StyleScroll(scroll)
        col.scroll = scroll
        return col
    end

    local equipCol = MakeColumn(pad, "EQUIPMENT", "01")
    local ammoCol = MakeColumn(pad + colW + gap, "AMMO", "02")
    ammoCol.scroll:SetTall(colH - S(62) - S(104)) -- (room for the hints and the count slider below the list)

    -- hints
    function equipCol:PaintOver(w, h)
        Text("LMB", "ZC_Gear_Small", S(22), h - S(34), col_text)
        Text("drop equipment", "ZC_Gear_Small", S(22) + S(34), h - S(34), col_dim)
    end

    -- ammo count slider (bottom of the ammo section)
    local sliderMin, sliderMax = 1, 60
    local slider = vgui.Create("DButton", ammoCol)
    slider:SetText("")
    slider:SetPos(S(22), colH - S(46))
    slider:SetSize(colW - S(44), S(30))
    local dragging = false
    local TRACK_X0 = S(60)
    local function TrackX1(w) return w - S(56) end -- (right up to the number)
    local function SetFrac(self, x)
        local x0, x1 = TRACK_X0, TrackX1(self:GetWide())
        local frac = math.Clamp((x - x0) / (x1 - x0), 0, 1)
        menu.dropCount = math.Round(sliderMin + frac * (sliderMax - sliderMin))
    end
    function slider:OnMousePressed(code)
        if code ~= MOUSE_LEFT then return end
        dragging = true
        self:MouseCapture(true)
        SetFrac(self, (self:CursorPos()))
    end
    function slider:OnMouseReleased(code)
        if code ~= MOUSE_LEFT then return end
        dragging = false
        self:MouseCapture(false)
    end
    function slider:OnCursorMoved(x)
        if dragging then SetFrac(self, x) end
    end
    function slider:Paint(w, h)
        local frac = (menu.dropCount - sliderMin) / (sliderMax - sliderMin)
        Text("COUNT", "ZC_Gear_Small", 0, h / 2, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local tx0, tx1 = TRACK_X0, TrackX1(w)
        surface.SetDrawColor(255, 255, 255, 70)
        surface.DrawRect(tx0, h / 2, tx1 - tx0, 1)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawRect(tx0, h / 2 - 1, (tx1 - tx0) * frac, 2)
        local kx = tx0 + (tx1 - tx0) * frac
        draw.NoTexture()
        local d = S(7)
        local dia = { { x = kx, y = h / 2 - d }, { x = kx + d, y = h / 2 }, { x = kx, y = h / 2 + d }, { x = kx - d, y = h / 2 } }
        surface.SetDrawColor(10, 10, 12, 255)
        surface.DrawPoly(dia)
        surface.DrawPoly({ dia[4], dia[3], dia[2], dia[1] })
        surface.SetDrawColor(255, 255, 255, 255)
        for i = 1, 4 do surface.DrawLine(dia[i].x, dia[i].y, dia[i % 4 + 1].x, dia[i % 4 + 1].y) end
        Text(tostring(menu.dropCount), "ZC_Gear_Big", w, h / 2, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    function ammoCol:PaintOver(w, h)
        Text("LMB", "ZC_Gear_Small", S(22), h - S(78), col_text)
        Text("drop count", "ZC_Gear_Small", S(22) + S(34), h - S(78), col_dim)
        Text("RMB", "ZC_Gear_Small", S(22) + S(130), h - S(78), col_text)
        Text("drop all", "ZC_Gear_Small", S(22) + S(164), h - S(78), col_dim)
    end

    -- the weight bar
    local weight = vgui.Create("DPanel", menu)
    weight:SetPos(pad, H - pad - weightH)
    weight:SetSize(W - pad * 2, weightH)
    weight.Paint = PaintWeight

    -- (re)build the rows from the player's real equipment / ammo
    function menu:Rebuild()
        local equipment = GetEquipment()
        local ammo = GetAmmo()

        equipCol.scroll:Clear()
        ammoCol.scroll:Clear()

        for i, item in ipairs(equipment) do AddEquipmentRow(equipCol.scroll, i, item) end
        for i, item in ipairs(ammo) do AddAmmoRow(ammoCol.scroll, i, item, menu) end

        local eqWeight, rounds, ammoWeight = 0, 0, 0
        for _, item in ipairs(equipment) do eqWeight = eqWeight + (item.mass or 0) end
        for _, item in ipairs(ammo) do rounds = rounds + item.count ammoWeight = ammoWeight + item.weight end
        equipCol.rightText = string.format("%.1f WT", eqWeight)
        ammoCol.rightText = string.format("%d ROUNDS  -  %.1f WT", rounds, ammoWeight)

        if #equipment == 0 then
            local empty = vgui.Create("DLabel")
            empty:SetText("")
            empty:Dock(TOP)
            empty:SetTall(S(60))
            function empty:Paint(w, h) Text("NOTHING EQUIPPED", "ZC_Gear_Label", S(8), S(10), col_dim) end
            equipCol.scroll:AddItem(empty)
        end
        if #ammo == 0 then
            local empty = vgui.Create("DLabel")
            empty:SetText("")
            empty:Dock(TOP)
            empty:SetTall(S(60))
            function empty:Paint(w, h) Text("NO AMMO", "ZC_Gear_Label", S(8), S(10), col_dim) end
            ammoCol.scroll:AddItem(empty)
        end
    end

    function menu:Close()
        if self.closing then return end
        self.closing = true
        self:SetMouseInputEnabled(false)
        for _, layer in ipairs(self.layers or {}) do
            if IsValid(layer) then layer:SetMouseInputEnabled(false) layer:AlphaTo(0, 0.12, 0) end
        end
        self:AlphaTo(0, 0.12, 0, function() if IsValid(self) then self:Remove() end end)
    end

    function menu:OnRemove()
        if hg.GearMenu.Panel == self then hg.GearMenu.Panel = nil end
        for _, layer in ipairs(self.layers or {}) do
            if IsValid(layer) then layer:Remove() end
        end
    end

    function menu:Think()
        if self.closing then return end

        -- clicking a panel raises it: keep the crosshair on top of everything, always
        local crosshairLayer = self.layers and self.layers[2]
        if IsValid(crosshairLayer) then crosshairLayer:MoveToFront() end

        -- esc menu, death or being knocked out closes it
        local p = LocalPlayer()
        local org = IsValid(p) and p.organism or nil
        if gui.IsGameUIVisible() or not IsValid(p) or not p:Alive() or (org and org.otrub) then
            self:Close()
            return
        end

        -- the lists follow what the player really has (drops, pickups ...)
        if (self.nextCheck or 0) < CurTime() then
            self.nextCheck = CurTime() + 0.2
            local sig = Signature()
            if sig ~= self.sig then
                self.sig = sig
                self:Rebuild()
            end
        end
    end

    local rebuild = menu.Rebuild
    function menu:Rebuild()
        rebuild(self)
        BlankCursor(self)
    end

    menu.sig = Signature()
    menu:Rebuild()
end

concommand.Add("hg_gearmenu", Open)

-- ---------------------------------------------------------------------------------------------
-- the radial menu entry: one "Gear" instead of "Drop Equipment" + "Drop Ammo"
-- ---------------------------------------------------------------------------------------------
hook.Add("radialOptions", "static-gear", function()
    local ply = LocalPlayer()
    local organism = ply.organism or {}
    if organism.otrub or not ply:Alive() then return end

    if #GetEquipment() == 0 and #GetAmmo() == 0 then return end

    -- (the fifth field is the icon: the old "Drop Equipment" one of the radial menu)
    hg.radialOptions[#hg.radialOptions + 1] = {
        function()
            RunConsoleCommand("hg_gearmenu")
            return 0
        end,
        "Gear",
        nil,
        nil,
        Material("radialmenu/droparmor.png", "smooth mips")
    }
end)

-- the old separate entries step aside (they check this)
hg.GearMenu.Loaded = true
