-- Shared look for the docked menu panels (Settings, Keybinds, Achievements, Information, Autopsy).
-- Everything is black / grey / white. Sizes are written for 1080p and scale with screen height.

if SERVER then return end

hg = hg or {}
hg.UIKit = hg.UIKit or {}
local K = hg.UIKit

local function U(n)
    return math.floor(n * ScrH() / 1080 + 0.5)
end
K.U = U

local FONT = "Arial"

local function CreateFonts()
    local function make(name, size, weight, italic)
        surface.CreateFont(name, {
            font = FONT,
            size = U(size),
            weight = weight,
            italic = italic or false,
            antialias = true,
            extended = true
        })
    end
    make("ZC_K_Kicker", 14, 700)
    make("ZC_K_Title", 42, 500)
    make("ZC_K_Nav", 22, 500)
    make("ZC_K_Num", 13, 600)
    make("ZC_K_Text", 21, 500)
    make("ZC_K_Small", 15, 500)
    make("ZC_K_Btn", 14, 700)
    make("ZC_K_Mid", 28, 500)
    make("ZC_K_Big", 46, 500)
end
hook.Add("OnScreenSizeChanged", "Static_UIKitFonts", CreateFonts)
CreateFonts()

-- palette follows the logo sheet: warm black #0B0B0C, ink #1A1A1C, paper #EDEDED, signal #FF4A2B
K.c = {
    text = Color(237, 237, 237),
    dim = Color(154, 152, 148),
    label = Color(172, 170, 166),
    card = Color(26, 26, 28, 235),
    card2 = Color(20, 20, 22, 235),
    line = Color(255, 255, 255, 40),
    line2 = Color(255, 255, 255, 90),
    white = Color(237, 237, 237),
    ink = Color(11, 11, 12),
    accent = Color(255, 74, 43),
}
local c = K.c

local col_disabled = Color(100, 100, 104)
local SOUND_CLICK = "ui/rem_click.wav"
K.SoundClick = SOUND_CLICK

-- ---------------------------------------------------------------------------
-- Drawing helpers
-- ---------------------------------------------------------------------------
-- surface.DrawPoly only fills clockwise polygons; drawing both orders makes the winding irrelevant
function K.Poly(points)
    draw.NoTexture()
    surface.DrawPoly(points)
    local rev = {}
    for i = #points, 1, -1 do rev[#rev + 1] = points[i] end
    surface.DrawPoly(rev)
end

-- bar with a vertical left edge and a leaning right edge, like the main menu bars
function K.Slanted(x, y, w, h, slant)
    K.Poly({
        {x = x, y = y},
        {x = x + w - slant, y = y},
        {x = x + w, y = y + h},
        {x = x, y = y + h},
    })
end

function K.Box(x, y, w, h, col)
    surface.SetDrawColor(col)
    surface.DrawRect(x, y, w, h)
end

function K.Outline(x, y, w, h, col, t)
    t = t or 1
    surface.SetDrawColor(col)
    surface.DrawRect(x, y, w, t)
    surface.DrawRect(x, y + h - t, w, t)
    surface.DrawRect(x, y, t, h)
    surface.DrawRect(x + w - t, y, t, h)
end

function K.Text(str, font, x, y, col, ax, ay)
    draw.SimpleText(str, font, x, y, col or c.text, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

function K.Fit(text, font, maxW)
    text = tostring(text or "")
    surface.SetFont(font)
    if surface.GetTextSize(text) <= maxW then return text end
    while #text > 1 and surface.GetTextSize(text .. "...") > maxW do
        text = string.sub(text, 1, (utf8.offset(text, -1) or #text) - 1)
    end
    return text .. "..."
end

-- splits text into lines no wider than maxW; returns at most maxLines lines
function K.Wrap(text, font, maxW, maxLines)
    local lines, line = {}, ""
    surface.SetFont(font)
    for word in string.gmatch(tostring(text or ""), "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if surface.GetTextSize(try) > maxW and line ~= "" then
            lines[#lines + 1] = line
            line = word
        else
            line = try
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    if maxLines and #lines > maxLines then
        for i = #lines, maxLines + 1, -1 do lines[i] = nil end
        lines[maxLines] = K.Fit(lines[maxLines] .. "...", font, maxW)
    end
    return lines
end

function K.FadeIn(panel)
    panel:SetAlpha(0)
    panel:AlphaTo(255, 0.15, 0)
end

-- ---------------------------------------------------------------------------
-- Buttons
-- ---------------------------------------------------------------------------
function K.Button(parent, label, onClick, primary)
    local btn = vgui.Create("DButton", parent)
    btn:SetText("")
    btn:SetCursor("hand")
    btn.Label = label
    btn.Primary = primary
    btn.Hover = 0
    surface.SetFont("ZC_K_Btn")
    local tw = surface.GetTextSize(string.upper(label))
    btn:SetSize(tw + U(40), U(34))
    btn.Think = function(self)
        self.Hover = LerpFT(0.25, self.Hover, self:IsHovered() and 1 or 0)
    end
    btn.Paint = function(self, w, h)
        local slant = U(6)
        if self.Primary then
            surface.SetDrawColor(255, Lerp(self.Hover, 74, 100), Lerp(self.Hover, 43, 68), 255)
            K.Slanted(0, 0, w, h, slant)
            K.Text(string.upper(self.Label), "ZC_K_Btn", w / 2 - slant / 2, h / 2, c.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            local v = Lerp(self.Hover, 26, 50)
            surface.SetDrawColor(v, v, v + 2, 240)
            K.Slanted(0, 0, w, h, slant)
            surface.SetDrawColor(255, Lerp(self.Hover, 255, 74), Lerp(self.Hover, 255, 43), 40 + 150 * self.Hover)
            surface.DrawRect(0, 0, w - slant, 1)
            surface.DrawRect(0, h - 1, w, 1)
            K.Text(string.upper(self.Label), "ZC_K_Btn", w / 2 - slant / 2, h / 2, c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        return true
    end
    btn.DoClick = function(self)
        surface.PlaySound(SOUND_CLICK)
        if onClick then onClick(self) end
    end
    return btn
end

-- ---------------------------------------------------------------------------
-- Header: small label, big title, buttons on the right, rule underneath
-- ---------------------------------------------------------------------------
function K.Header(parent, kicker, title)
    local header = vgui.Create("DPanel", parent)
    header:Dock(TOP)
    header:SetTall(U(100))
    header.Kicker = kicker
    header.Title = title
    header.Buttons = {}

    header.Paint = function(self, w, h)
        K.Text(string.upper(self.Kicker or ""), "ZC_K_Kicker", U(2), U(10), c.label)
        K.Text(self.Title or "", "ZC_K_Title", 0, U(30), c.text)
        K.Box(0, h - 1, w, 1, c.line)
    end

    function header:SetTitle(text) self.Title = text end
    function header:SetKicker(text) self.Kicker = text end

    function header:AddButton(label, onClick, primary)
        local b = K.Button(self, label, onClick, primary)
        self.Buttons[#self.Buttons + 1] = b
        self:InvalidateLayout()
        return b
    end

    header.PerformLayout = function(self, w, h)
        local total = 0
        for _, b in ipairs(self.Buttons) do total = total + b:GetWide() + U(10) end
        local x = w - total + U(10)
        for _, b in ipairs(self.Buttons) do
            b:SetPos(x, U(36))
            x = x + b:GetWide() + U(10)
        end
    end

    return header
end

function K.Footer(parent, left, right)
    local footer = vgui.Create("DPanel", parent)
    footer:Dock(BOTTOM)
    footer:SetTall(U(48))
    footer.Left = left
    footer.Right = right
    footer.Paint = function(self, w, h)
        K.Box(0, 0, w, 1, c.line)
        K.Text(string.upper(self.Left or ""), "ZC_K_Kicker", U(2), h / 2 + U(2), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        K.Text(string.upper(self.Right or ""), "ZC_K_Kicker", w - U(2), h / 2 + U(2), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    return footer
end

-- ---------------------------------------------------------------------------
-- Numbered list of sections on the left of a page
-- items: { {key=, title=, disabled=} }
-- ---------------------------------------------------------------------------
function K.NavList(parent, items, getActive, onSelect, width)
    local list = vgui.Create("DPanel", parent)
    list:Dock(LEFT)
    list:SetWide(width or U(250))
    list:DockMargin(0, U(20), U(22), 0)
    list.Paint = function() end
    list.Buttons = {}

    for i, item in ipairs(items) do
        local btn = vgui.Create("DButton", list)
        btn:SetText("")
        btn:Dock(TOP)
        btn:SetTall(U(52))
        btn:DockMargin(0, 0, 0, U(8))
        btn:SetCursor(item.disabled and "arrow" or "hand")
        btn.Hover = 0
        btn.Active = 0
        btn.Think = function(self)
            self.Hover = LerpFT(0.25, self.Hover, (not item.disabled and self:IsHovered()) and 1 or 0)
            self.Active = LerpFT(0.2, self.Active, getActive() == item.key and 1 or 0)
        end
        btn.Paint = function(self, w, h)
            local hl = math.max(self.Hover, self.Active * 0.85)
            local v = Lerp(hl, 26, 52)
            surface.SetDrawColor(v, v, v + 2, item.disabled and 150 or 240)
            K.Slanted(0, 0, w, h, U(8))
            if hl > 0.02 then
                surface.SetDrawColor(255, 74, 43, 255 * hl)
                surface.DrawRect(0, 0, U(3), h)
            end
            local col = item.disabled and col_disabled or c.text
            local num = item.disabled and col_disabled or c.dim
            K.Text(string.format("%02d", i), "ZC_K_Num", U(24), h / 2, num, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Text(string.upper(item.title), "ZC_K_Nav", U(60), h / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return true
        end
        btn.DoClick = function(self)
            if item.disabled then return end
            surface.PlaySound(SOUND_CLICK)
            onSelect(item.key)
        end
        list.Buttons[i] = btn
    end

    return list
end

-- ---------------------------------------------------------------------------
-- Scroll bar, text entry, rows
-- ---------------------------------------------------------------------------
function K.SkinScroll(scroll)
    scroll.Paint = function() end
    local bar = scroll:GetVBar()
    bar:SetWide(U(5))
    bar:SetHideButtons(true)
    function bar:Paint(w, h)
        surface.SetDrawColor(255, 255, 255, 14)
        surface.DrawRect(0, 0, w, h)
    end
    function bar.btnGrip:Paint(w, h)
        if self:IsHovered() then
            surface.SetDrawColor(255, 74, 43, 230)
        else
            surface.SetDrawColor(237, 237, 237, 110)
        end
        surface.DrawRect(0, 0, w, h)
    end
end

function K.SkinEntry(entry, placeholder)
    entry:SetFont("ZC_K_Small")
    entry:SetTextColor(c.text)
    entry:SetCursorColor(c.accent)
    entry.Paint = function(self, w, h)
        surface.SetDrawColor(14, 14, 16, 240)
        surface.DrawRect(0, 0, w, h)
        K.Outline(0, 0, w, h, self:HasFocus() and Color(255, 74, 43, 210) or Color(255, 255, 255, 60))
        if placeholder and self:GetText() == "" and not self:HasFocus() then
            K.Text(string.upper(placeholder), "ZC_K_Kicker", U(14), h / 2, c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        self:DrawTextEntryText(c.text, Color(255, 74, 43, 90), c.accent)
    end
end

-- a settings style row: title and wrapped help text on the left, controls are added on the right
function K.Row(parent, title, help, tall)
    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:DockMargin(0, 0, U(14), 0)
    row:SetTall(tall or U(76))
    row.Title = title
    row.Help = help or ""
    row.TextFrac = 0.55
    row.Paint = function(self, w, h)
        K.Text(self.Title, "ZC_K_Text", U(4), U(12), c.text)
        local maxW = math.floor(w * self.TextFrac)
        if self.HelpWidth ~= maxW then
            self.HelpWidth = maxW
            self.HelpLines = K.Wrap(self.Help, "ZC_K_Small", maxW, 2)
        end
        for i, line in ipairs(self.HelpLines or {}) do
            K.Text(line, "ZC_K_Small", U(4), U(40) + (i - 1) * U(16), c.dim)
        end
        K.Box(0, h - 1, w, 1, Color(255, 255, 255, 22))
    end
    return row
end

function K.Section(parent, text)
    local label = vgui.Create("DPanel", parent)
    label:Dock(TOP)
    label:SetTall(U(40))
    label.Paint = function(self, w, h)
        K.Text(string.upper(text), "ZC_K_Kicker", U(4), h - U(8), c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end
    return label
end

-- ---------------------------------------------------------------------------
-- Controls
-- ---------------------------------------------------------------------------
function K.Toggle(parent, get, set)
    local toggle = vgui.Create("DButton", parent)
    toggle:SetText("")
    toggle:SetCursor("hand")
    toggle:SetSize(U(66), U(30))
    toggle.Anim = get() and 1 or 0
    toggle.Paint = function(self, w, h)
        local on = get() and 1 or 0
        self.Anim = Lerp(math.min(FrameTime() * 14, 1), self.Anim, on)
        local a = self.Anim
        surface.SetDrawColor(Lerp(a, 36, 255), Lerp(a, 36, 74), Lerp(a, 38, 43), 255)
        surface.DrawRect(0, 0, w, h)
        K.Outline(0, 0, w, h, Color(255, Lerp(a, 255, 120), Lerp(a, 255, 96), 60 + 80 * a))
        local kw = U(22)
        local kx = Lerp(a, U(4), w - kw - U(4))
        local k = Lerp(a, 128, 14)
        surface.SetDrawColor(k, k, k + 2, 255)
        surface.DrawRect(kx, U(4), kw, h - U(8))
        return true
    end
    toggle.DoClick = function()
        surface.PlaySound(SOUND_CLICK)
        set(not get())
    end
    return toggle
end

-- get01() -> 0..1 ; set01(frac) is called while dragging ; text() -> string shown to the left of the track
function K.Slider(parent, width, get01, set01, text)
    local slider = vgui.Create("DButton", parent)
    slider:SetText("")
    slider:SetCursor("hand")
    slider:SetSize(width, U(30))
    slider.Frac = get01()
    slider.Drag = false
    local valueW = text and U(70) or 0

    slider.Think = function(self)
        if not self.Drag then self.Frac = get01() end
    end
    slider.Paint = function(self, w, h)
        local tx, tw = 0, w - valueW
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawRect(tx, h / 2 - 1, tw, 2)
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(tx, h / 2 - 1, tw * self.Frac, 2)
        local kx = math.Clamp(tw * self.Frac - U(4), 0, tw - U(8))
        surface.DrawRect(kx, h / 2 - U(9), U(8), U(18))
        K.Text(text and text() or "", "ZC_K_Small", w, h / 2, c.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        return true
    end
    local function drag(self, x)
        local tw = self:GetWide() - valueW
        self.Frac = math.Clamp(x / tw, 0, 1)
        set01(self.Frac)
    end
    slider.OnMousePressed = function(self, code)
        if code ~= MOUSE_LEFT then return end
        self.Drag = true
        self:MouseCapture(true)
        drag(self, self:CursorPos())
    end
    slider.OnMouseReleased = function(self, code)
        if code ~= MOUSE_LEFT then return end
        self.Drag = false
        self:MouseCapture(false)
    end
    slider.OnCursorMoved = function(self, x)
        if self.Drag then drag(self, x) end
    end
    return slider
end

-- a framed box with a label, used for stat cards and similar
function K.DrawCard(x, y, w, h, accent)
    surface.SetDrawColor(c.card)
    surface.DrawRect(x, y, w, h)
    if accent then
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(x, y, U(3), h)
    end
end
