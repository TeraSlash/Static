-- The radial menu, rebuilt as an inventory-style window. It opens with the radial menu's key (cl_hud.lua hands every
-- hg.CreateRadialMenu call over to it), so it IS the radial menu now:
--   * sections down the left: ACTIONS (everything the radial menu used to list: posture, gestures, weapon menu, drop weapon ...
--     the sub-menus open inside the same list, with a BACK row), EQUIPMENT, AMMO, ATTACHMENTS
--   * carried weight in the title bar (the same weight the movement code uses: hg.CalculateWeight = weapons + ammo + armor
--     mass; speed follows 1 / (weight / 140 + 1). 140 is only a recommended maximum - there is no hard cap, you just
--     keep getting slower)
--   * every list can be searched and sorted by item / category
--   ACTIONS      LMB / RMB do what the radial entry did on LMB / RMB (the entry's own hint, e.g. "RMB - Menu", is the grey text)
--   EQUIPMENT    worn armor / flashlight / sling / brass knuckles: LMB drops the piece
--   AMMO         LMB drops "count" rounds of the type, RMB drops all of it (the Count slider sets "count")
--   ATTACHMENTS  carried attachments: LMB puts one on the weapon in your hands, RMB takes it off, DROP throws it away
-- Console commands: hg_inventory / hg_gearmenu (open / close), hg_get_attachments (opens it on ATTACHMENTS).
-- Badly hurt (the radial menu only allowed a cry for help then) the window only shows that one action.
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
-- look (the Static palette: warm black, ink, paper, signal red)
-- ---------------------------------------------------------------------------------------------
local function S(n)
    return math.floor(n * ScrH() / 1080 + 0.5)
end

local function CreateFonts()
    local function make(name, size, weight)
        surface.CreateFont(name, { font = "Arial", size = S(size), weight = weight, antialias = true, extended = true })
    end
    make("ZC_Inv_Title", 24, 700)
    make("ZC_Inv_Name", 18, 600)
    make("ZC_Inv_Cat", 15, 600)
    make("ZC_Inv_Small", 13, 700)
    make("ZC_Inv_Num", 20, 700)
    make("ZC_Inv_Big", 26, 700)
end
CreateFonts()
hook.Add("OnScreenSizeChanged", "Static_InvFonts", CreateFonts)

local col_black = Color(11, 11, 12)
local col_ink = Color(26, 26, 28)
local col_text = Color(237, 237, 237)
local col_dim = Color(154, 152, 148)
local col_sig = Color(255, 74, 43)

local function Text(str, font, x, y, color, ax, ay)
    draw.SimpleText(str, font, x, y, color, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

local function Outline(x, y, w, h, col, t)
    t = t or 1
    surface.SetDrawColor(col)
    surface.DrawRect(x, y, w, t)
    surface.DrawRect(x, y + h - t, w, t)
    surface.DrawRect(x, y, t, h)
    surface.DrawRect(x + w - t, y, t, h)
end

local function Poly(pts)
    draw.NoTexture()
    surface.DrawPoly(pts)
    local rev = {}
    for i = #pts, 1, -1 do rev[#rev + 1] = pts[i] end
    surface.DrawPoly(rev) -- (both windings: a convex poly only shows with the right one)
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
hook.Add("OnScreenSizeChanged", "Static_InvCaches", function() fitCache = {} end)

local iconCache = {}
local function IconMaterial(path)
    if not path or path == "" then return nil end
    if iconCache[path] == nil then
        local mat = Material(path, "smooth mips")
        iconCache[path] = (mat and not mat:IsError()) and mat or false
    end
    return iconCache[path] or nil
end

local function DrawIcon(mat, x, y, size, alpha)
    surface.SetDrawColor(255, 255, 255, alpha or 235)
    surface.SetMaterial(mat)
    local mw, mh = math.max(mat:Width(), 1), math.max(mat:Height(), 1)
    local scale = math.min(size / mw, size / mh)
    local w, h = mw * scale, mh * scale
    surface.DrawTexturedRect(x + (size - w) / 2, y + (size - h) / 2, w, h)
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
                category = string.upper(tostring(placement)),
                protection = data and data.protection or 0,
                mass = data and data.mass or 1,
                icon = hg.armorIcons and hg.armorIcons[att],
                armor = true,
            }
        end
    end

    local weapons = (ply:GetNetVar("Inventory", {}) or {})["Weapons"] or {}
    for _, item in ipairs(INVENTORY_ITEMS) do
        if weapons[item.key] then
            out[#out + 1] = { key = item.key, name = item.name, category = string.upper(item.slot), mass = 1 }
        end
    end

    return out
end

local ammoIconCache = {}
local function AmmoIcon(ammoName)
    if ammoIconCache[ammoName] ~= nil then return ammoIconCache[ammoName] or nil end

    local info = hg.ammotypeshuy and hg.ammotypeshuy[ammoName]
    local ammoID = info and info.name
    local path
    if ammoID then
        local stored = scripted_ents.GetStored("ent_ammo_" .. ammoID)
        path = stored and stored.t and stored.t.IconOverride or hg.ammoents and hg.ammoents[ammoID] and hg.ammoents[ammoID].Icon
    end
    local mat = IconMaterial(path)
    ammoIconCache[ammoName] = mat or false
    return mat
end

local function GetAmmo()
    local out = {}
    for id, count in pairs(LocalPlayer():GetAmmo()) do
        if count > 0 then
            local name = game.GetAmmoName(id) or ("Ammo " .. id)
            out[#out + 1] = {
                id = id,
                name = name,
                category = "AMMUNITION",
                count = count,
                mass = (game.GetAmmoForce(id) * count) / 1500,
                iconMat = AmmoIcon(name),
            }
        end
    end
    return out
end

local ATT_CATEGORY = {
    sight = "SIGHT", barrel = "MUZZLE", underbarrel = "UNDERBARREL", magwell = "MAGWELL", mount = "MOUNT", grip = "GRIP",
}

local function AttachmentCategory(name)
    for placement, list in pairs(hg.attachments or {}) do
        if istable(list) and list[name] then
            return ATT_CATEGORY[placement] or string.upper(tostring(placement))
        end
    end
    return "ATTACHMENT"
end

local function GetAttachments()
    local out = {}
    if not hg.GetAttachmentsInv then return out end

    for _, entry in ipairs(hg.GetAttachmentsInv() or {}) do
        local key, onWeapon = entry[1], entry[2]
        local label = hg.attachmentslaunguage and hg.attachmentslaunguage[key]
        if isstring(key) and label then
            out[#out + 1] = {
                key = key,
                name = label,
                category = AttachmentCategory(key),
                onWeapon = onWeapon and true or false,
                icon = hg.attachmentsIcons and hg.attachmentsIcons[key],
            }
        end
    end
    return out
end

-- ---- actions (the radial menu's entries) ----
-- an entry is { [1] = function(mouseClick, subIndex), [2] = label (string / function), [3] = has sub buttons,
-- [4] = the sub button labels, [5] = icon (Material / function) }
local function Resolve(value)
    if isfunction(value) then
        local ok, result = pcall(value)
        return ok and result or nil
    end
    return value
end

local function EntryItems(entry, out)
    if not istable(entry) or not isfunction(entry[1]) then return end

    local label = tostring(Resolve(entry[2]) or "")
    local name, hint = string.match(label, "^(.-)\n(.*)$")
    name = name or label
    hint = hint and string.upper(string.gsub(hint, "\n", " / ")) or "ACTION"
    local icon = Resolve(entry[5])
    if icon ~= nil and type(icon) ~= "IMaterial" then icon = nil end

    if entry[3] and istable(entry[4]) then
        for i, sub in ipairs(entry[4]) do
            out[#out + 1] = {
                name = name .. ": " .. tostring(Resolve(sub) or i), category = hint, iconMat = icon,
                act = function(click) return entry[1](click, i) end,
            }
        end
    else
        out[#out + 1] = { name = name, category = hint, iconMat = icon, act = function(click) return entry[1](click, 1) end }
    end
end

local function IsPaining()
    local org = LocalPlayer().organism
    return org and org.pain and (org.pain > 100 or (org.brain or 0) > 0.2) or false
end

-- every radial entry the game's hooks list right now (the same loop the radial menu ran)
local function GatherEntries()
    hg.radialOptions = {}
    for id, fn in SortedPairs(hook.GetTable()["radialOptions"] or {}) do
        local ok, err = pcall(fn)
        if not ok then ErrorNoHalt("[radialOptions " .. tostring(id) .. "] " .. tostring(err) .. "\n") end
    end
    return hg.radialOptions
end

local function GetActions(menu)
    local out = {}

    if IsPaining() then
        out[1] = { name = "Cry for help", category = "ACTION", act = function() RunConsoleCommand("hg_phrase") end }
        return out
    end

    local stack = menu and menu.subStack
    if stack and #stack > 0 then
        out[1] = { name = "< BACK", category = "", act = function() menu:PopSub() return -1 end, back = true }
        for _, entry in ipairs(stack[#stack]) do EntryItems(entry, out) end
        return out
    end

    for _, entry in ipairs(GatherEntries()) do EntryItems(entry, out) end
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

local function StatusOf(total)
    if total < NO_PENALTY then return "LIGHT" end
    if total < HEAVY then return "LOADED" end
    if total < RECOMMENDED_MAX then return "HEAVY" end
    return "OVERLOADED"
end

local function Signature(menu)
    local parts = {}
    for _, item in ipairs(GetActions(menu)) do parts[#parts + 1] = item.name .. "|" .. item.category end
    for _, item in ipairs(GetEquipment()) do parts[#parts + 1] = item.key end
    for _, item in ipairs(GetAmmo()) do parts[#parts + 1] = item.id .. ":" .. item.count end
    for _, item in ipairs(GetAttachments()) do parts[#parts + 1] = item.key .. (item.onWeapon and "+" or "-") end
    return table.concat(parts, ",")
end

-- ---------------------------------------------------------------------------------------------
-- sections
-- ---------------------------------------------------------------------------------------------
local nextDrop = 0
local function CanDrop()
    if CurTime() < nextDrop then return false end
    nextDrop = CurTime() + DROP_COOLDOWN
    return true
end

local function DrawSectionIcon(id, x, y, size, col)
    surface.SetDrawColor(col)
    if id == "actions" then
        -- a ring of dots around a centre dot, like the radial menu
        local cx, cy, r = x + size / 2, y + size / 2, size * 0.38
        local d = math.max(3, size * 0.16)
        for i = 0, 7 do
            local a = math.rad(i * 45)
            surface.DrawRect(cx + math.cos(a) * r - d / 2, cy + math.sin(a) * r - d / 2, d, d)
        end
        surface.DrawRect(cx - d / 2, cy - d / 2, d, d)
    elseif id == "equipment" then
        -- a vest: two shoulder straps and a body
        Poly({ {x = x + size * 0.18, y = y + size * 0.10}, {x = x + size * 0.38, y = y + size * 0.10}, {x = x + size * 0.50, y = y + size * 0.30},
               {x = x + size * 0.62, y = y + size * 0.10}, {x = x + size * 0.82, y = y + size * 0.10}, {x = x + size * 0.90, y = y + size * 0.45},
               {x = x + size * 0.82, y = y + size * 0.92}, {x = x + size * 0.18, y = y + size * 0.92}, {x = x + size * 0.10, y = y + size * 0.45} })
        surface.SetDrawColor(col_black)
        surface.DrawRect(x + size * 0.34, y + size * 0.52, size * 0.32, math.max(2, size * 0.07))
    elseif id == "ammo" then
        -- three cartridges
        for i = 0, 2 do
            local bx = x + size * (0.12 + i * 0.30)
            surface.DrawRect(bx, y + size * 0.42, size * 0.22, size * 0.50)
            Poly({ {x = bx, y = y + size * 0.42}, {x = bx + size * 0.11, y = y + size * 0.10}, {x = bx + size * 0.22, y = y + size * 0.42} })
            surface.SetDrawColor(col_black)
            surface.DrawRect(bx, y + size * 0.50, size * 0.22, math.max(1, size * 0.04))
            surface.SetDrawColor(col)
        end
    else
        -- attachments: a scope-like tube on a rail
        surface.DrawRect(x + size * 0.08, y + size * 0.40, size * 0.84, size * 0.20)
        surface.DrawRect(x + size * 0.22, y + size * 0.22, size * 0.14, size * 0.18)
        surface.DrawRect(x + size * 0.64, y + size * 0.22, size * 0.14, size * 0.18)
        surface.DrawRect(x + size * 0.18, y + size * 0.62, size * 0.64, size * 0.12)
        surface.DrawRect(x + size * 0.30, y + size * 0.74, size * 0.10, size * 0.14)
        surface.DrawRect(x + size * 0.60, y + size * 0.74, size * 0.10, size * 0.14)
    end
end

local SECTIONS = {
    {
        id = "actions", name = "ACTIONS", empty = "NOTHING TO DO RIGHT NOW", defaultSort = false,
        hint = { {"LMB", "use"}, {"RMB", "alternative / menu"} },
        get = GetActions,
    },
    {
        id = "equipment", name = "EQUIPMENT", empty = "NOTHING EQUIPPED", defaultSort = "category",
        hint = { {"LMB", "drop"} },
        get = GetEquipment,
    },
    {
        id = "ammo", name = "AMMO", empty = "NO AMMO", defaultSort = "item",
        hint = { {"LMB", "drop count"}, {"RMB", "drop all"} },
        get = GetAmmo,
    },
    {
        id = "attachments", name = "ATTACHMENTS", empty = "NO ATTACHMENTS", defaultSort = "item",
        hint = { {"LMB", "put on weapon"}, {"RMB", "take off"} },
        get = GetAttachments,
    },
}

local function SectionById(id)
    for i, sec in ipairs(SECTIONS) do
        if sec.id == id then return sec, i end
    end
    return SECTIONS[1], 1
end

-- ---------------------------------------------------------------------------------------------
-- the window
-- ---------------------------------------------------------------------------------------------
local function StyleScroll(scroll)
    local sbar = scroll:GetVBar()
    sbar:SetHideButtons(true)
    sbar:SetWide(S(6))
    function sbar:Paint(w, h) surface.SetDrawColor(255, 255, 255, 14) surface.DrawRect(0, 0, w, h) end
    function sbar.btnGrip:Paint(w, h)
        if self:IsHovered() then surface.SetDrawColor(255, 74, 43, 230) else surface.SetDrawColor(237, 237, 237, 110) end
        surface.DrawRect(0, 0, w, h)
    end
end

local function AddRow(menu, scroll, sec, item)
    local row = vgui.Create("DButton")
    row:SetText("")
    row:Dock(TOP)
    row:DockMargin(0, 0, S(8), S(2))
    row:SetTall(S(46))
    scroll:AddItem(row)

    local iconMat = item.iconMat or IconMaterial(item.icon)

    function row:Paint(w, h)
        local hov = self:IsHovered()
        self.sel = Lerp(math.min(FrameTime() * 14, 1), self.sel or 0, hov and 1 or 0)

        surface.SetDrawColor(26, 26, 28, 235 * (0.55 + 0.45 * self.sel))
        surface.DrawRect(0, 0, w, h)
        if item.onWeapon then
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, S(3), h)
        elseif self.sel > 0.02 then
            surface.SetDrawColor(255, 74, 43, 255 * self.sel)
            surface.DrawRect(0, 0, S(3), h)
        end

        local iconSize = h - S(10)
        local iconX = S(12)
        if iconMat then
            DrawIcon(iconMat, iconX, (h - iconSize) / 2, iconSize)
        else
            surface.SetDrawColor(255, 255, 255, 22)
            surface.DrawRect(iconX, (h - iconSize) / 2, iconSize, iconSize)
            Text(string.upper(string.sub(item.name, 1, 1)), "ZC_Inv_Name", iconX + iconSize / 2, h / 2, col_dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        local nameX = iconX + iconSize + S(14)
        local catX = w * 0.60
        Text(FitText(item.name, "ZC_Inv_Name", catX - nameX - S(10)), "ZC_Inv_Name", nameX, h / 2, col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        Text(item.category, "ZC_Inv_Cat", catX, h / 2, item.onWeapon and col_sig or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        if sec.id == "ammo" then
            Text(tostring(item.count), "ZC_Inv_Num", w - S(78), h / 2, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            Text(string.format("%.1f", item.mass), "ZC_Inv_Cat", w - S(14), h / 2, col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        elseif sec.id == "equipment" then
            if item.armor then
                Text(string.format("%.1f", item.protection or 0), "ZC_Inv_Num", w - S(78), h / 2, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
            Text(string.format("%.1f", item.mass or 0), "ZC_Inv_Cat", w - S(14), h / 2, col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        else
            if item.onWeapon then
                Text("ON WEAPON", "ZC_Inv_Small", w - S(88), h / 2, col_sig, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end

        if hov then Outline(0, 0, w, h, Color(255, 255, 255, 40)) end
    end

    if sec.id == "equipment" then
        function row:DoClick()
            if not CanDrop() then return end
            RunConsoleCommand("hg_drop_equipment", item.key)
        end
    elseif sec.id == "ammo" then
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
    elseif sec.id == "actions" then
        -- what the radial menu did: the entry's function gets the mouse button; it closes the menu unless it asks to stay
        local function Use(click)
            menu.subPushed = false
            local ok, result = pcall(item.act, click)
            if not ok then
                ErrorNoHalt("[inventory action] " .. tostring(result) .. "\n")
                return
            end
            if menu.subPushed or item.back then return end
            if result ~= -1 and click ~= (result or 2) then menu:Close() end
        end
        function row:DoClick() Use(1) end
        function row:DoRightClick() Use(2) end
    else
        function row:DoClick()
            if item.onWeapon then return end
            RunConsoleCommand("ZB_AttachAdd", item.key)
        end
        function row:DoRightClick()
            if not item.onWeapon then return end
            RunConsoleCommand("ZB_AttachRemove", item.key)
        end

        local drop = vgui.Create("DButton", row)
        drop:SetText("")
        drop:SetSize(S(64), S(30))
        drop:SetCursor("hand")
        function row:PerformLayout(w, h)
            drop:SetPos(w - drop:GetWide() - S(10), (h - drop:GetTall()) / 2)
        end
        function drop:Paint(w, h)
            local hov = self:IsHovered()
            surface.SetDrawColor(hov and 255 or 40, hov and 74 or 26, hov and 43 or 26, hov and 255 or 235)
            surface.DrawRect(0, 0, w, h)
            Outline(0, 0, w, h, Color(255, 255, 255, hov and 0 or 50))
            Text("DROP", "ZC_Inv_Small", w / 2, h / 2, hov and col_black or col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        function drop:DoClick()
            if not CanDrop() then return end
            RunConsoleCommand("ZB_AttachDrop", item.key)
        end
    end

    return row
end

function hg.GearMenu.Open(sectionId)
    if IsValid(hg.GearMenu.Panel) and not hg.GearMenu.Panel.closing then
        if sectionId then
            hg.GearMenu.Panel:SetSection(sectionId)
        else
            hg.GearMenu.Panel:Close()
        end
        return
    end

    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end

    local W = math.min(ScrW() - S(60), S(980))
    local H = math.min(ScrH() - S(40), S(760))

    local TITLE_H = S(56)
    local SIDE_W = S(76)
    local PAD = S(14)

    local menu = vgui.Create("DPanel")
    hg.GearMenu.Panel = menu
    menu:SetSize(W, H)
    menu:Center()
    menu:MakePopup()
    menu:SetKeyboardInputEnabled(false)
    menu:SetAlpha(0)
    menu:AlphaTo(255, 0.15, 0)
    menu.dropCount = 10
    menu.section = SectionById(sectionId or hg.GearMenu.LastSection or "actions").id
    menu.filter = ""
    menu.sortKey = nil -- (nil: each section's own default order)
    menu.sortAsc = true
    menu.counts = {}
    menu.subStack = {}
    menu.tiles = {}

    -- a see-through layer behind the menu: clicking outside closes it
    local backdrop = vgui.Create("DPanel")
    backdrop:SetPos(0, 0)
    backdrop:SetSize(ScrW(), ScrH())
    backdrop:MakePopup()
    backdrop:SetKeyboardInputEnabled(false)
    backdrop:SetAlpha(0)
    backdrop:AlphaTo(255, 0.15, 0)
    function backdrop:Paint(w, h) surface.SetDrawColor(0, 0, 0, 110) surface.DrawRect(0, 0, w, h) end
    function backdrop:OnMousePressed() if IsValid(menu) then menu:Close() end end
    backdrop:MoveToBack()
    menu:MoveToFront()
    menu.layers = { backdrop }

    function menu:Paint(w, h)
        surface.SetDrawColor(11, 11, 12, 244)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(18, 18, 20, 255)
        surface.DrawRect(0, 0, SIDE_W, h)
        Outline(0, 0, w, h, Color(255, 255, 255, 40))

        -- title bar
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(0, 0, S(90), S(3))
        Text("INVENTORY", "ZC_Inv_Title", PAD, TITLE_H / 2 + S(1), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local total, equipment, ammo, weapons, speed = CalcWeight()
        local boxW, boxH = S(170), S(34)
        local boxX, boxY = w - PAD - S(44) - S(12) - boxW, (TITLE_H - boxH) / 2
        surface.SetDrawColor(26, 26, 28, 255)
        surface.DrawRect(boxX, boxY, boxW, boxH)
        Outline(boxX, boxY, boxW, boxH, Color(255, 255, 255, 70))
        Text(string.format("%.2f / %d", total, RECOMMENDED_MAX), "ZC_Inv_Num", boxX + boxW / 2, boxY + boxH / 2, total >= HEAVY and col_sig or col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        Text(StatusOf(total), "ZC_Inv_Small", boxX - S(14), TITLE_H / 2 - S(8), col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        Text(string.format("SPEED %d%%", math.Round(speed * 100)), "ZC_Inv_Small", boxX - S(14), TITLE_H / 2 + S(9), col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

        -- weight bar under the title bar (ticks at "no penalty" and "heavy")
        local by = TITLE_H
        surface.SetDrawColor(255, 255, 255, 20)
        surface.DrawRect(0, by, w, S(4))
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(0, by, w * math.Clamp(total / RECOMMENDED_MAX, 0, 1), S(4))
        surface.SetDrawColor(255, 255, 255, 120)
        surface.DrawRect(w * NO_PENALTY / RECOMMENDED_MAX, by, 1, S(4))
        surface.DrawRect(w * HEAVY / RECOMMENDED_MAX, by, 1, S(4))
        surface.SetDrawColor(255, 255, 255, 30)
        surface.DrawRect(0, by + S(4), w, 1)

        -- the weight split under the toolbar, right side of the footer
        local fy = h - S(44)
        surface.SetDrawColor(255, 255, 255, 22)
        surface.DrawRect(SIDE_W + PAD, fy, w - SIDE_W - PAD * 2, 1)
        Text(string.format("EQUIPMENT %.1f   AMMO %.1f   WEAPONS %.1f", equipment, ammo, weapons), "ZC_Inv_Small", w - PAD, fy + S(22), col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

        local sec = SectionById(self.section)
        local x = SIDE_W + PAD
        for _, hint in ipairs(sec.hint) do
            Text(hint[1], "ZC_Inv_Small", x, fy + S(22), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            surface.SetFont("ZC_Inv_Small")
            x = x + surface.GetTextSize(hint[1]) + S(8)
            Text(hint[2], "ZC_Inv_Small", x, fy + S(22), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            x = x + surface.GetTextSize(hint[2]) + S(22)
        end
    end

    -- close button
    local close = vgui.Create("DButton", menu)
    close:SetText("")
    close:SetSize(S(36), S(36))
    close:SetPos(W - PAD - S(36), (TITLE_H - S(36)) / 2)
    function close:Paint(w, h)
        local hov = self:IsHovered()
        surface.SetDrawColor(hov and 255 or 26, hov and 74 or 26, hov and 43 or 28, 255)
        surface.DrawRect(0, 0, w, h)
        Outline(0, 0, w, h, Color(255, 255, 255, hov and 0 or 70))
        local m = S(11)
        surface.SetDrawColor(hov and col_black or col_text)
        surface.DrawLine(m, m, w - m, h - m)
        surface.DrawLine(m + 1, m, w - m + 1, h - m)
        surface.DrawLine(w - m, m, m, h - m)
        surface.DrawLine(w - m + 1, m, m + 1, h - m)
    end
    function close:DoClick() menu:Close() end

    -- section tiles
    local listTop = TITLE_H + S(4) + PAD
    for i, sec in ipairs(SECTIONS) do
        local tile = vgui.Create("DButton", menu)
        tile:SetText("")
        tile:SetCursor("hand")
        tile:SetSize(S(56), S(56))
        tile:SetPos((SIDE_W - S(56)) / 2, listTop + (i - 1) * S(64))
        tile:SetTooltip(sec.name)
        menu.tiles[sec.id] = tile
        function tile:Paint(w, h)
            local active = menu.section == sec.id
            self.sel = Lerp(math.min(FrameTime() * 14, 1), self.sel or 0, (active or self:IsHovered()) and 1 or 0)
            surface.SetDrawColor(26, 26, 28, 255)
            surface.DrawRect(0, 0, w, h)
            if active then
                surface.SetDrawColor(255, 74, 43, 255)
                surface.DrawRect(0, 0, S(3), h)
                Outline(0, 0, w, h, Color(255, 74, 43, 150))
            elseif self:IsHovered() then
                Outline(0, 0, w, h, Color(255, 255, 255, 80))
            end
            local c = active and col_sig or col_text
            DrawSectionIcon(sec.id, (w - S(30)) / 2, (h - S(30)) / 2 - S(2), S(30), Color(c.r, c.g, c.b, active and 255 or 190))

            local n = menu.counts[sec.id] or 0
            if n > 0 and sec.id ~= "actions" then
                Text(tostring(n), "ZC_Inv_Small", w - S(6), h - S(6), active and col_text or col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            end
        end
        function tile:DoClick()
            surface.PlaySound("ui/rem_click.wav")
            menu:SetSection(sec.id)
        end
    end

    -- toolbar: search + sort buttons (+ the section name)
    local content = vgui.Create("DPanel", menu)
    content:SetPos(SIDE_W + PAD, listTop)
    content:SetSize(W - SIDE_W - PAD * 2, H - listTop - S(52))
    content.Paint = function() end

    local toolbar = vgui.Create("DPanel", content)
    toolbar:Dock(TOP)
    toolbar:SetTall(S(36))
    toolbar:DockMargin(0, 0, 0, S(10))
    toolbar.Paint = function(self, w, h)
        local sec = SectionById(menu.section)
        Text(sec.name, "ZC_Inv_Small", w, h / 2, col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local search = vgui.Create("DTextEntry", toolbar)
    search:Dock(LEFT)
    search:SetWide(S(250))
    search:DockMargin(0, 0, S(10), 0)
    search:SetFont("ZC_Inv_Cat")
    search:SetTextColor(col_text)
    search:SetCursorColor(col_sig)
    search:SetPaintBackground(false)
    function search:Paint(w, h)
        surface.SetDrawColor(14, 14, 16, 245)
        surface.DrawRect(0, 0, w, h)
        Outline(0, 0, w, h, self:HasFocus() and Color(255, 74, 43, 220) or Color(255, 255, 255, 60))
        if self:GetText() == "" and not self:HasFocus() then
            Text("SEARCH", "ZC_Inv_Small", S(12), h / 2, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        self:DrawTextEntryText(col_text, Color(255, 74, 43, 90), col_sig)
    end
    function search:OnGetFocus() menu:SetKeyboardInputEnabled(true) end
    function search:OnLoseFocus() menu:SetKeyboardInputEnabled(false) end
    function search:OnChange()
        menu.filter = string.lower(self:GetValue() or "")
        menu:RebuildList()
    end

    local function SortButton(label, key)
        local btn = vgui.Create("DButton", toolbar)
        btn:SetText("")
        btn:SetCursor("hand")
        btn:Dock(LEFT)
        surface.SetFont("ZC_Inv_Small")
        btn:SetWide(surface.GetTextSize(label) + S(44))
        btn:DockMargin(0, 0, S(6), 0)
        function btn:Paint(w, h)
            local active = (menu.sortKey or SectionById(menu.section).defaultSort) == key
            local hov = self:IsHovered()
            surface.SetDrawColor(active and 36 or 26, active and 36 or 26, active and 38 or 28, 255)
            surface.DrawRect(0, 0, w, h)
            Outline(0, 0, w, h, active and Color(255, 74, 43, 190) or Color(255, 255, 255, hov and 90 or 50))
            Text(label, "ZC_Inv_Small", S(14), h / 2, active and col_text or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if active then
                surface.SetDrawColor(255, 74, 43, 255)
                local ax, ay = w - S(16), h / 2
                if menu.sortAsc then
                    Poly({ {x = ax - S(4), y = ay + S(3)}, {x = ax + S(4), y = ay + S(3)}, {x = ax, y = ay - S(3)} })
                else
                    Poly({ {x = ax - S(4), y = ay - S(3)}, {x = ax + S(4), y = ay - S(3)}, {x = ax, y = ay + S(3)} })
                end
            end
        end
        function btn:DoClick()
            if (menu.sortKey or SectionById(menu.section).defaultSort) == key then
                menu.sortKey = key
                menu.sortAsc = not menu.sortAsc
            else
                menu.sortKey = key
                menu.sortAsc = true
            end
            menu:RebuildList()
        end
    end
    SortButton("ITEM", "item")
    SortButton("CATEGORY", "category")

    -- footer: ammo count slider (only in the ammo section)
    local footer = vgui.Create("DPanel", content)
    footer:Dock(BOTTOM)
    footer:SetTall(S(40))
    footer.Paint = function() end

    local sliderMin, sliderMax = 1, 60
    local slider = vgui.Create("DButton", footer)
    slider:SetText("")
    slider:SetSize(S(330), S(30))
    local dragging = false
    local TRACK_X0 = S(64)
    local function TrackX1(w) return w - S(50) end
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
        Text("COUNT", "ZC_Inv_Small", 0, h / 2, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local tx0, tx1 = TRACK_X0, TrackX1(w)
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawRect(tx0, h / 2, tx1 - tx0, 2)
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(tx0, h / 2, (tx1 - tx0) * frac, 2)
        local kx = tx0 + (tx1 - tx0) * frac
        surface.SetDrawColor(237, 237, 237, 255)
        surface.DrawRect(kx - S(4), h / 2 - S(8), S(8), S(18))
        Text(tostring(menu.dropCount), "ZC_Inv_Num", w, h / 2, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    function footer:PerformLayout(w, h)
        slider:SetPos(w - slider:GetWide(), (h - slider:GetTall()) / 2)
        slider:SetVisible(menu.section == "ammo")
    end

    local scroll = vgui.Create("DScrollPanel", content)
    scroll:Dock(FILL)
    StyleScroll(scroll)
    menu.scroll = scroll

    -- ---------------------------------------------------------------------------------------
    -- lists
    -- ---------------------------------------------------------------------------------------
    local function Matches(item)
        if menu.filter == "" then return true end
        return string.find(string.lower(item.name), menu.filter, 1, true) ~= nil
            or string.find(string.lower(item.category or ""), menu.filter, 1, true) ~= nil
    end

    function menu:RebuildList()
        local sec = SectionById(self.section)
        local vbar = scroll:GetVBar()
        local keep = IsValid(vbar) and vbar:GetScroll() or 0

        scroll:Clear()

        local items = {}
        for _, item in ipairs(self.data[sec.id] or {}) do
            if Matches(item) then items[#items + 1] = item end
        end

        local key, asc = self.sortKey or sec.defaultSort, self.sortAsc
        if key then
        table.sort(items, function(a, b)
            local av, bv
            if key == "category" then
                av, bv = a.category, b.category
                if av == bv then av, bv = a.name, b.name end
            else
                av, bv = a.name, b.name
            end
            if asc then return av < bv end
            return av > bv
        end)
        end

        for _, item in ipairs(items) do AddRow(self, scroll, sec, item) end

        if #items == 0 then
            local empty = vgui.Create("DPanel")
            empty:Dock(TOP)
            empty:SetTall(S(60))
            function empty:Paint(w, h)
                Text(self.text, "ZC_Inv_Small", S(6), S(14), col_dim)
            end
            empty.text = (menu.filter ~= "" and "NOTHING MATCHES THE SEARCH") or sec.empty
            scroll:AddItem(empty)
        end

        if IsValid(vbar) then vbar:SetScroll(keep) end
        footer:InvalidateLayout(true)
    end

    function menu:Rebuild()
        self.data = {}
        for _, sec in ipairs(SECTIONS) do
            self.data[sec.id] = sec.get(self)
            self.counts[sec.id] = #self.data[sec.id]
        end

        -- badly hurt: only the one action, no other section
        local hurt = IsPaining()
        for id, tile in pairs(self.tiles) do
            tile:SetVisible(not hurt or id == "actions")
        end
        if hurt then self.section = "actions" end

        self:RebuildList()
    end

    -- sub-menus (an action that used to open another radial menu): shown in the ACTIONS list with a BACK row
    function menu:PushSub(options)
        self.subStack[#self.subStack + 1] = options
        self.subPushed = true
        self.section = "actions"
        self.filter = ""
        self.sig = nil
        self:Rebuild()
    end

    function menu:PopSub()
        self.subStack[#self.subStack] = nil
        self.subPushed = true
        self.sig = nil
        self:Rebuild()
    end

    function menu:SetSection(id)
        if self.section == id then return end
        if IsPaining() and id ~= "actions" then return end
        self.section = id
        self.sortKey = nil
        self.sortAsc = true
        scroll:GetVBar():SetScroll(0)
        self:RebuildList()
    end

    function menu:Close()
        if self.closing then return end
        self.closing = true
        hg.GearMenu.LastSection = self.section
        self:SetMouseInputEnabled(false)
        self:SetKeyboardInputEnabled(false)
        for _, layer in ipairs(self.layers or {}) do
            if IsValid(layer) then layer:SetMouseInputEnabled(false) layer:AlphaTo(0, 0.1, 0) end
        end
        self:AlphaTo(0, 0.1, 0, function() if IsValid(self) then self:Remove() end end)
    end

    function menu:OnRemove()
        if hg.GearMenu.Panel == self then hg.GearMenu.Panel = nil end
        for _, layer in ipairs(self.layers or {}) do
            if IsValid(layer) then layer:Remove() end
        end
    end

    function menu:Think()
        if self.closing then return end

        -- esc menu, death or being knocked out closes it
        local p = LocalPlayer()
        local org = IsValid(p) and p.organism or nil
        if gui.IsGameUIVisible() or not IsValid(p) or not p:Alive() or (org and org.otrub) then
            self:Close()
            return
        end

        -- the lists follow what the player really has (drops, pickups, attachments put on / taken off ...)
        if (self.nextCheck or 0) < CurTime() then
            self.nextCheck = CurTime() + 0.2
            local sig = Signature(self)
            if sig ~= self.sig then
                self.sig = sig
                self:Rebuild()
            end
        end
    end

    menu.sig = Signature(menu)
    menu:Rebuild()
end

concommand.Add("hg_inventory", function() hg.GearMenu.Open() end)
concommand.Add("hg_gearmenu", function() hg.GearMenu.Open() end)

-- ---------------------------------------------------------------------------------------------
-- cl_hud.lua hands every hg.CreateRadialMenu call over to this:
--   no argument      the radial key was pressed: open the window (or close it when it is already open)
--   a list           an action wants a sub-menu: it opens inside the ACTIONS list
-- ---------------------------------------------------------------------------------------------
function hg.GearMenu.HandleRadial(options)
    if options then
        local panel = hg.GearMenu.Panel
        if not (IsValid(panel) and not panel.closing) then
            hg.GearMenu.Open("actions")
            panel = hg.GearMenu.Panel
        end
        if IsValid(panel) then panel:PushSub(options) end
        return true
    end

    hg.GearMenu.Open()
    return true
end

-- the old separate entries step aside (they check this)
hg.GearMenu.Loaded = true
