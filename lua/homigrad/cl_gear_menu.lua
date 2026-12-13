-- The radial menu, rebuilt as an inventory-style window. It opens with the radial menu's key (cl_hud.lua hands every
-- hg.CreateRadialMenu call over to it), so it IS the radial menu now:
--   * sections down the left: ACTIONS (everything the radial menu used to list: posture, gestures, weapon menu, drop weapon ...
--     the sub-menus open inside the same list, with a BACK row and a breadcrumb), EQUIPMENT, AMMO, ATTACHMENTS
--   * carried weight in the title bar (the same weight the movement code uses: hg.CalculateWeight = weapons + ammo + armor
--     mass; speed follows 1 / (weight / 140 + 1). 140 is only a recommended maximum - there is no hard cap, you just
--     keep getting slower). The bar under it is split into equipment / ammo / weapons, with ticks at the thresholds
--   * every list can be searched and sorted by item / category
--   * a detail panel on the right shows the row the mouse was last over (a figure with the worn pieces, a cartridge strip
--     with the drop count, the attachment, the action) and carries the buttons for it
--   * every icon is the game's own: the radial entry's icon, hg.armorIcons, the ammo entity icon, hg.attachmentsIcons and the
--     inventory icons of the flashlight / sling / brass knuckles. Nothing is drawn up here.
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
    make("ZC_Inv_Hero", 42, 700)
    make("ZC_Inv_Weight", 46, 700)
    make("ZC_Inv_Title", 24, 700)
    make("ZC_Inv_Name", 19, 700)
    make("ZC_Inv_Sub", 14, 500)
    make("ZC_Inv_Cat", 14, 700)
    make("ZC_Inv_Small", 13, 700)
    make("ZC_Inv_Tiny", 11, 700)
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
    { key = "hg_flashlight", name = "Flashlight", slot = "Item", icon = "vgui/hud/hmcd_flash" },
    { key = "hg_sling", name = "Sling", slot = "Item", icon = "vgui/inventory/tactical_sling" },
    { key = "hg_brassknuckles", name = "Brass Knuckles", slot = "Item", icon = "vgui/inventory/weapon_brassknuckles" },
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
                sub = string.format("Protection %.1f  /  worn", data and data.protection or 0),
            }
        end
    end

    local weapons = (ply:GetNetVar("Inventory", {}) or {})["Weapons"] or {}
    for _, item in ipairs(INVENTORY_ITEMS) do
        if weapons[item.key] then
            out[#out + 1] = { key = item.key, name = item.name, category = string.upper(item.slot), mass = 1, icon = item.icon, sub = "Carried" }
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
                sub = "Ammunition",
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
                sub = onWeapon and "Fitted to the weapon in your hands" or "In your inventory",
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
                name = name .. ": " .. tostring(Resolve(sub) or i), entryName = name, category = hint, iconMat = icon,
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

local SECTIONS = {
    {
        id = "actions", name = "ACTIONS", empty = "NOTHING TO DO RIGHT NOW", defaultSort = false,
        hint = { {"LMB", "USE"}, {"RMB", "ALTERNATIVE / MENU"} },
        get = GetActions,
    },
    {
        id = "equipment", name = "EQUIPMENT", empty = "NOTHING EQUIPPED", defaultSort = "category",
        hint = { {"LMB", "DROP"} },
        get = GetEquipment,
    },
    {
        id = "ammo", name = "AMMO", empty = "NO AMMO", defaultSort = "item",
        hint = { {"LMB", "DROP COUNT"}, {"RMB", "DROP ALL"} },
        get = GetAmmo,
    },
    {
        id = "attachments", name = "ATTACHMENTS", empty = "NO ATTACHMENTS", defaultSort = "item",
        hint = { {"LMB", "PUT ON"}, {"RMB", "TAKE OFF"} },
        get = GetAttachments,
    },
}

local function SectionById(id)
    for i, sec in ipairs(SECTIONS) do
        if sec.id == id then return sec, i end
    end
    return SECTIONS[1], 1
end

-- the biggest protection / mass any armor piece has (the stat bars are drawn against these)
local statMax
local function StatMax()
    if statMax then return statMax end
    local p, m, any = 1, 1, false
    for _, list in pairs(hg.armor or {}) do
        if istable(list) then
            for _, data in pairs(list) do
                if istable(data) then
                    any = true
                    p = math.max(p, tonumber(data.protection) or 0)
                    m = math.max(m, tonumber(data.mass) or 0)
                end
            end
        end
    end
    local result = { p, m }
    if any then statMax = result end
    return result
end

-- which part of the figure an armor placement lights up, and where its label points (fractions of the figure height)
local PLACEMENT_PARTS = { head = {"head"}, face = {"head"}, ears = {"head"}, torso = {"chest"} }
local PLACEMENT_ANCHOR = {
    head = {0.002, 0.045, "HEAD"}, face = {0.002, 0.085, "FACE"}, ears = {0.040, 0.060, "EARS"}, torso = {0.000, 0.235, "TORSO"},
}
local FIGURE_ORDER = {"lleg", "rleg", "larm", "rarm", "belly", "chest", "head"}

local function DrawFigure(cx, top, H, hot)
    local parts = hg.StaticMenu and hg.StaticMenu.DummyParts
    if not parts then return end

    for _, name in ipairs(FIGURE_ORDER) do
        local def = parts[name]
        if def then
            if hot[name] then surface.SetDrawColor(255, 74, 43, 255) else surface.SetDrawColor(34, 34, 36, 255) end
            local t = def.tris
            for i = 1, #t - 5, 6 do
                Poly({
                    {x = cx + t[i] * H, y = top + t[i + 1] * H},
                    {x = cx + t[i + 2] * H, y = top + t[i + 3] * H},
                    {x = cx + t[i + 4] * H, y = top + t[i + 5] * H},
                })
            end

            surface.SetDrawColor(237, 237, 237, hot[name] and 210 or 70)
            local p = def.poly
            local n = #p
            for i = 1, n - 1, 2 do
                local j = i + 2
                if j > n then j = 1 end
                surface.DrawLine(cx + p[i] * H, top + p[i + 1] * H, cx + p[j] * H, top + p[j + 1] * H)
            end
        end
    end
end

-- a rectangle with the right side leaning (the slanted buttons of the Static menu)
local function SlantedBox(x, y, w, h, lean, col)
    surface.SetDrawColor(col)
    Poly({ {x = x, y = y}, {x = x + w, y = y}, {x = x + w + lean, y = y + h}, {x = x, y = y + h} })
end

local function KeyChip(x, y, key, label)
    surface.SetFont("ZC_Inv_Small")
    local kw = surface.GetTextSize(key) + S(16)
    local kh = S(26)
    surface.SetDrawColor(26, 26, 28, 255)
    surface.DrawRect(x, y, kw, kh)
    Outline(x, y, kw, kh, Color(255, 255, 255, 80))
    Text(key, "ZC_Inv_Small", x + kw / 2, y + kh / 2, col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    local lw = 0
    if label and label ~= "" then
        Text(label, "ZC_Inv_Small", x + kw + S(10), y + kh / 2, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        lw = surface.GetTextSize(label) + S(10)
    end
    return x + kw + lw + S(28)
end

-- ---------------------------------------------------------------------------------------------
-- the window
-- ---------------------------------------------------------------------------------------------
local function StyleScroll(scroll)
    local sbar = scroll:GetVBar()
    sbar:SetHideButtons(true)
    sbar:SetWide(S(6))
    function sbar:Paint(w, h) surface.SetDrawColor(255, 255, 255, 18) surface.DrawRect(0, 0, w, h) end
    function sbar.btnGrip:Paint(w, h)
        if self:IsHovered() then surface.SetDrawColor(255, 74, 43, 230) else surface.SetDrawColor(237, 237, 237, 110) end
        surface.DrawRect(0, 0, w, h)
    end
end

local function ItemUID(item)
    return tostring(item.key or item.id or item.name)
end

local function AddRow(menu, scroll, sec, item)
    local row = vgui.Create("DButton")
    row:SetText("")
    row:Dock(TOP)
    row:DockMargin(0, 0, S(14), S(8))
    row:SetTall(S(64))
    scroll:AddItem(row)

    local iconMat = item.iconMat or IconMaterial(item.icon)
    local uid = ItemUID(item)
    local maxProt = StatMax()[1]

    function row:OnCursorEntered() menu.selUid = uid end

    function row:Paint(w, h)
        local hov = self:IsHovered()
        local selected = menu.selUid == uid or (menu.selUid == nil and menu.visible and menu.visible[1] == item)
        self.sel = Lerp(math.min(FrameTime() * 14, 1), self.sel or 0, (hov or selected) and 1 or 0)

        surface.SetDrawColor(26 + 10 * self.sel, 26 + 10 * self.sel, 28 + 10 * self.sel, 190 + 55 * self.sel)
        surface.DrawRect(0, 0, w, h)
        if item.onWeapon then
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, S(4), h)
        elseif self.sel > 0.02 then
            surface.SetDrawColor(255, 74, 43, 255 * self.sel)
            surface.DrawRect(0, 0, S(4), h)
        end

        -- the item's own icon, as the game gives it
        local box = h - S(16)
        local iconX = S(14)
        surface.SetDrawColor(14, 14, 16, 255)
        surface.DrawRect(iconX, (h - box) / 2, box, box)
        if iconMat then
            DrawIcon(iconMat, iconX + S(2), (h - box) / 2 + S(2), box - S(4))
        else
            Text(string.upper(string.sub(item.name, 1, 1)), "ZC_Inv_Name", iconX + box / 2, h / 2, col_dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        local nameX = iconX + box + S(18)
        local catX = w * 0.54
        local nameY = item.sub and (h / 2 - S(10)) or (h / 2)
        Text(FitText(item.name, "ZC_Inv_Name", catX - nameX - S(10)), "ZC_Inv_Name", nameX, nameY, col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if item.sub then
            Text(FitText(item.sub, "ZC_Inv_Sub", catX - nameX - S(10)), "ZC_Inv_Sub", nameX, h / 2 + S(11), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        Text(item.category or "", "ZC_Inv_Cat", catX, h / 2, item.onWeapon and col_sig or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        if sec.id == "ammo" then
            Text(tostring(item.count), "ZC_Inv_Num", w - S(18), h / 2 - S(8), col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            Text(string.format("ROUNDS  /  %.1f WT", item.mass), "ZC_Inv_Tiny", w - S(18), h / 2 + S(12), col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        elseif sec.id == "equipment" then
            if item.armor then
                -- protection as ten ticks, against the strongest piece in the game
                local lit = math.Clamp(math.Round(10 * (item.protection or 0) / math.max(maxProt, 1)), 0, 10)
                local tx = w - S(210)
                for t = 0, 9 do
                    surface.SetDrawColor(237, 237, 237, t < lit and 230 or 40)
                    surface.DrawRect(tx + t * S(9), h / 2 - S(10), S(5), S(20))
                end
            end
            Text(string.format("%.1f", item.mass or 0), "ZC_Inv_Num", w - S(18), h / 2, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        elseif sec.id == "attachments" then
            if item.onWeapon then
                Text("ON WEAPON", "ZC_Inv_Cat", w - S(18), h / 2, col_sig, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end

        if hov then Outline(0, 0, w, h, Color(255, 255, 255, 45)) end
    end

    if sec.id == "equipment" then
        function row:DoClick()
            if not CanDrop() then return end
            RunConsoleCommand("hg_drop_equipment", item.key)
        end
    elseif sec.id == "ammo" then
        function row:DoClick() menu:DropAmmo(item, false) end
        function row:DoRightClick() menu:DropAmmo(item, true) end
    elseif sec.id == "actions" then
        function row:DoClick() menu:UseAction(item, 1) end
        function row:DoRightClick() menu:UseAction(item, 2) end
    else
        function row:DoClick() menu:PutOn(item) end
        function row:DoRightClick() menu:TakeOff(item) end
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

    local W = math.min(ScrW() - S(60), S(1540))
    local H = math.min(ScrH() - S(40), S(900))

    local RAIL_W = S(104)
    local PAD = S(32)
    local TOP = S(196)                        -- where the toolbar / list / detail panel start
    local FOOT_H = S(96)
    local CX = RAIL_W + PAD
    local avail = W - RAIL_W - PAD * 2 - S(36)
    local LW = math.floor(avail * 0.58)       -- list width
    local RX = CX + LW + S(36)                -- detail panel x
    local RW = W - RX - PAD
    local PH = H - TOP - FOOT_H               -- list / detail height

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
    menu.subTitles = {}
    menu.tiles = {}
    menu.visible = {}
    menu.selUid = nil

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

    -- the selected item (what the detail panel shows): the last row the mouse was over, else the first one
    function menu:GetSelected()
        local list = self.visible or {}
        if self.selUid then
            for _, item in ipairs(list) do
                if ItemUID(item) == self.selUid then return item end
            end
        end
        for _, item in ipairs(list) do
            if not item.back then return item end
        end
        return nil
    end

    local function SummaryText(self)
        local list = self.visible or {}
        local n = #list
        if self.section == "actions" then
            if #self.subStack > 0 then n = n - 1 end
            return n .. (n == 1 and " ACTION" or " ACTIONS")
        elseif self.section == "equipment" then
            local wt = 0
            for _, item in ipairs(list) do wt = wt + (item.mass or 0) end
            return string.format("%d %s  /  %.1f WT", n, n == 1 and "ITEM" or "ITEMS", wt)
        elseif self.section == "ammo" then
            local wt = 0
            for _, item in ipairs(list) do wt = wt + (item.mass or 0) end
            return string.format("%d %s  /  %.1f WT", n, n == 1 and "TYPE" or "TYPES", wt)
        end
        return n .. (n == 1 and " ATTACHMENT" or " ATTACHMENTS")
    end

    function menu:Paint(w, h)
        surface.SetDrawColor(11, 11, 12, 246)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(18, 18, 20, 255)
        surface.DrawRect(0, 0, RAIL_W, h)
        Outline(0, 0, w, h, Color(255, 255, 255, 36))

        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(0, 0, S(150), S(4))

        -- title
        Text("STATIC  /  CARRIED", "ZC_Inv_Small", CX + S(2), S(34), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        Text("INVENTORY", "ZC_Inv_Hero", CX, S(66), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local total, equipment, ammo, weapons, speed = CalcWeight()

        -- carried weight, status and speed
        local wx = w - S(560)
        Text("CARRIED WEIGHT", "ZC_Inv_Small", wx, S(30), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local numStr = string.format("%.1f", total)
        Text(numStr, "ZC_Inv_Weight", wx, S(62), total >= HEAVY and col_sig or col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        surface.SetFont("ZC_Inv_Weight")
        local nw = surface.GetTextSize(numStr)
        Text("/ " .. RECOMMENDED_MAX, "ZC_Inv_Num", wx + nw + S(8), S(68), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local status = StatusOf(total)
        surface.SetFont("ZC_Inv_Small")
        local pw = surface.GetTextSize(status) + S(40)
        SlantedBox(wx + S(230), S(46), pw, S(32), S(8), Color(26, 26, 28, 255))
        Text(status, "ZC_Inv_Small", wx + S(230) + pw / 2, S(62), total >= HEAVY and col_sig or col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        local sx = wx + S(230) + pw + S(34)
        Text("SPEED", "ZC_Inv_Small", sx, S(52), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        Text(string.format("%d%%", math.Round(speed * 100)), "ZC_Inv_Name", sx, S(72), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        -- weight bar: equipment / ammo / weapons, ticks at the thresholds
        local by, bh = S(116), S(14)
        local bx0, bx1 = CX, w - PAD
        local bw = bx1 - bx0
        surface.SetDrawColor(255, 255, 255, 18)
        surface.DrawRect(bx0, by, bw, bh)

        local segs = {
            { equipment, Color(237, 237, 237), "EQUIPMENT" },
            { ammo, Color(255, 74, 43), "AMMO" },
            { weapons, Color(141, 139, 135), "WEAPONS" },
        }
        local x = bx0
        for _, seg in ipairs(segs) do
            local sw = math.min(bw * seg[1] / RECOMMENDED_MAX, bx1 - x)
            if sw > 0 then
                surface.SetDrawColor(seg[2])
                surface.DrawRect(x, by, sw, bh)
                surface.SetDrawColor(11, 11, 12, 255)
                surface.DrawRect(x + sw - 1, by, 1, bh)
                x = x + sw
            end
        end

        local ticks = {
            { NO_PENALTY, "NO PENALTY  " .. NO_PENALTY, false },
            { HEAVY, "HEAVY  " .. HEAVY, false },
            { RECOMMENDED_MAX, "MAX  " .. RECOMMENDED_MAX, true },
        }
        for _, tk in ipairs(ticks) do
            local px = bx0 + bw * tk[1] / RECOMMENDED_MAX
            surface.SetDrawColor(255, 255, 255, 140)
            surface.DrawRect(px - (tk[3] and 1 or 0), by - S(6), 1, bh + S(12))
            Text(tk[2], "ZC_Inv_Tiny", px + (tk[3] and -S(8) or S(8)), by + S(31), col_dim, tk[3] and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        -- what the bar is made of, next to the title
        local lx = CX + S(330)
        for i, seg in ipairs(segs) do
            local ex = lx + (i - 1) * S(160)
            surface.SetDrawColor(seg[2])
            surface.DrawRect(ex, S(60), S(10), S(10))
            Text(string.format("%s %.1f", seg[3], seg[1]), "ZC_Inv_Tiny", ex + S(18), S(65), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        surface.SetDrawColor(255, 255, 255, 30)
        surface.DrawRect(RAIL_W, S(170), w - RAIL_W, 1)

        -- footer: the keys of this section
        local fy = h - S(82)
        surface.SetDrawColor(255, 255, 255, 30)
        surface.DrawRect(CX, fy, w - CX - PAD, 1)
        local kx = CX
        local sec = SectionById(self.section)
        for _, hint in ipairs(sec.hint) do kx = KeyChip(kx, fy + S(28), hint[1], hint[2]) end

        local closeKey = input.LookupBinding and input.LookupBinding("+menu")
        if closeKey and closeKey ~= "" then
            surface.SetFont("ZC_Inv_Small")
            local label = string.upper(closeKey)
            local cw = surface.GetTextSize(label) + S(16) + S(10) + surface.GetTextSize("CLOSE")
            KeyChip(w - PAD - cw, fy + S(28), label, "CLOSE")
        end
    end

    -- close button
    local close = vgui.Create("DButton", menu)
    close:SetText("")
    close:SetSize(S(46), S(46))
    close:SetPos(W - PAD - S(46) + S(2), S(28))
    function close:Paint(w, h)
        local hov = self:IsHovered()
        surface.SetDrawColor(hov and 255 or 26, hov and 74 or 26, hov and 43 or 28, 255)
        surface.DrawRect(0, 0, w, h)
        Outline(0, 0, w, h, Color(255, 255, 255, hov and 0 or 70))
        local m = S(15)
        surface.SetDrawColor(hov and col_black or col_text)
        surface.DrawLine(m, m, w - m, h - m)
        surface.DrawLine(m + 1, m, w - m + 1, h - m)
        surface.DrawLine(w - m, m, m, h - m)
        surface.DrawLine(w - m + 1, m, m + 1, h - m)
    end
    function close:DoClick() menu:Close() end

    -- section tiles: text only (no drawn icons - the game's own icons are on the items)
    for i, sec in ipairs(SECTIONS) do
        local tile = vgui.Create("DButton", menu)
        tile:SetText("")
        tile:SetCursor("hand")
        tile:SetSize(S(80), S(100))
        tile:SetPos(S(12), TOP + (i - 1) * S(112))
        menu.tiles[sec.id] = tile
        function tile:Paint(w, h)
            local active = menu.section == sec.id
            self.sel = Lerp(math.min(FrameTime() * 14, 1), self.sel or 0, (active or self:IsHovered()) and 1 or 0)
            surface.SetDrawColor(active and 35 or 26, active and 35 or 26, active and 37 or 28, 255)
            surface.DrawRect(0, 0, w, h)
            if active then
                surface.SetDrawColor(255, 74, 43, 255)
                surface.DrawRect(0, 0, S(4), h)
                Outline(0, 0, w, h, Color(255, 74, 43, 120))
            elseif self:IsHovered() then
                Outline(0, 0, w, h, Color(255, 255, 255, 80))
            end
            local n = menu.counts[sec.id] or 0
            if sec.id == "actions" and #menu.subStack > 0 then n = math.max(n - 1, 0) end
            Text(tostring(n), "ZC_Inv_Big", w / 2 + S(2), h * 0.40, active and col_sig or col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            Text(sec.name, "ZC_Inv_Tiny", w / 2 + S(2), h * 0.74, active and col_text or col_dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        function tile:DoClick()
            surface.PlaySound("ui/rem_click.wav")
            menu:SetSection(sec.id)
        end
    end

    -- toolbar: search + sort buttons (+ a summary)
    local content = vgui.Create("DPanel", menu)
    content:SetPos(CX, TOP)
    content:SetSize(LW, PH)
    content.Paint = function() end

    local toolbar = vgui.Create("DPanel", content)
    toolbar:Dock(TOP)
    toolbar:SetTall(S(42))
    toolbar:DockMargin(0, 0, 0, S(10))
    toolbar.Paint = function(self, w, h)
        Text(SummaryText(menu), "ZC_Inv_Small", w, h / 2, col_dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local search = vgui.Create("DTextEntry", toolbar)
    search:Dock(LEFT)
    search:SetWide(S(270))
    search:DockMargin(0, 0, S(16), 0)
    search:SetFont("ZC_Inv_Cat")
    search:SetTextColor(col_text)
    search:SetCursorColor(col_sig)
    search:SetPaintBackground(false)
    function search:Paint(w, h)
        surface.SetDrawColor(14, 14, 16, 245)
        surface.DrawRect(0, 0, w, h)
        Outline(0, 0, w, h, self:HasFocus() and Color(255, 74, 43, 220) or Color(255, 255, 255, 56))
        if self:GetText() == "" and not self:HasFocus() then
            Text("SEARCH", "ZC_Inv_Small", S(46), h / 2, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        -- magnifier
        surface.SetDrawColor(col_dim)
        surface.DrawOutlinedRect(S(15), h / 2 - S(8), S(14), S(14), 2)
        surface.DrawLine(S(28), h / 2 + S(5), S(34), h / 2 + S(11))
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
        btn:SetWide(surface.GetTextSize(label) + S(52))
        btn:DockMargin(0, 0, S(8), 0)
        function btn:Paint(w, h)
            local active = (menu.sortKey or SectionById(menu.section).defaultSort) == key
            local hov = self:IsHovered()
            surface.SetDrawColor(active and 44 or 26, active and 44 or 26, active and 46 or 28, 255)
            surface.DrawRect(0, 0, w, h)
            if active then
                surface.SetDrawColor(255, 74, 43, 255)
                surface.DrawRect(0, h - S(2), w, S(2))
            elseif hov then
                Outline(0, 0, w, h, Color(255, 255, 255, 70))
            end
            Text(label, "ZC_Inv_Small", S(18), h / 2, active and col_text or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if active then
                surface.SetDrawColor(255, 74, 43, 255)
                local ax, ay = w - S(20), h / 2
                if menu.sortAsc then
                    Poly({ {x = ax - S(5), y = ay + S(3)}, {x = ax + S(5), y = ay + S(3)}, {x = ax, y = ay - S(4)} })
                else
                    Poly({ {x = ax - S(5), y = ay - S(3)}, {x = ax + S(5), y = ay - S(3)}, {x = ax, y = ay + S(4)} })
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

    -- the line above the list: the column name, or where you are inside the action sub-menus
    local header = vgui.Create("DPanel", content)
    header:Dock(TOP)
    header:SetTall(S(22))
    header.Paint = function(self, w, h)
        if #menu.subStack > 0 then
            local trail = "ACTIONS"
            for _, title in ipairs(menu.subTitles) do trail = trail .. "  >  " .. string.upper(tostring(title)) end
            Text(trail, "ZC_Inv_Tiny", S(82), h / 2, col_sig, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        else
            Text("NAME", "ZC_Inv_Tiny", S(82), h / 2, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    local scroll = vgui.Create("DScrollPanel", content)
    scroll:Dock(FILL)
    StyleScroll(scroll)
    menu.scroll = scroll

    -- ---------------------------------------------------------------------------------------
    -- actions of the items
    -- ---------------------------------------------------------------------------------------
    -- what the radial menu did: the entry's function gets the mouse button; it closes the menu unless it asks to stay
    function menu:UseAction(item, click)
        if not item then return end
        self.subPushed = false
        self.pendingTitle = item.entryName or item.name
        local ok, result = pcall(item.act, click)
        if not ok then
            ErrorNoHalt("[inventory action] " .. tostring(result) .. "\n")
            return
        end
        if self.subPushed or item.back then return end
        if result ~= -1 and click ~= (result or 2) then self:Close() end
    end

    function menu:DropAmmo(item, all)
        if not item or not CanDrop() then return end
        net.Start("drop_ammo")
            net.WriteFloat(item.id)
            net.WriteFloat(all and item.count or math.min(self.dropCount, item.count))
        net.SendToServer()
    end

    function menu:PutOn(item)
        if not item or item.onWeapon then return end
        RunConsoleCommand("ZB_AttachAdd", item.key)
    end

    function menu:TakeOff(item)
        if not item or not item.onWeapon then return end
        RunConsoleCommand("ZB_AttachRemove", item.key)
    end

    -- ---------------------------------------------------------------------------------------
    -- detail panel (right): what the selected row is, and the buttons for it
    -- ---------------------------------------------------------------------------------------
    local detail = vgui.Create("DPanel", menu)
    detail:SetPos(RX, TOP)
    detail:SetSize(RW, PH)
    menu.detail = detail

    local function DetailButton(label, primary, onClick)
        local btn = vgui.Create("DButton", detail)
        btn:SetText("")
        btn:SetCursor("hand")
        btn:SetSize(S(190), S(46))
        btn.label = label
        function btn:Paint(w, h)
            local hov = self:IsHovered()
            local text = self.label
            if isfunction(text) then text = text() end
            if primary then
                SlantedBox(0, 0, w - S(9), h, S(9), hov and Color(255, 110, 82, 255) or Color(255, 74, 43, 255))
                Text(text, "ZC_Inv_Cat", (w - S(9)) / 2, h / 2, col_black, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            else
                SlantedBox(0, 0, w - S(9), h, S(9), hov and Color(60, 60, 63, 255) or Color(44, 44, 46, 255))
                Text(text, "ZC_Inv_Cat", (w - S(9)) / 2, h / 2, col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end
        function btn:DoClick() onClick(menu:GetSelected()) end
        return btn
    end

    local btnA = DetailButton(function()
        local sec, item = menu.section, menu:GetSelected()
        if sec == "ammo" and item then return "DROP " .. math.min(menu.dropCount, item.count) end
        if sec == "attachments" and item then return item.onWeapon and "TAKE OFF" or "PUT ON" end
        if sec == "actions" then return "USE" end
        return "DROP"
    end, true, function(item)
        if not item then return end
        local sec = menu.section
        if sec == "ammo" then
            menu:DropAmmo(item, false)
        elseif sec == "attachments" then
            if item.onWeapon then menu:TakeOff(item) else menu:PutOn(item) end
        elseif sec == "actions" then
            menu:UseAction(item, 1)
        elseif CanDrop() then
            RunConsoleCommand("hg_drop_equipment", item.key)
        end
    end)

    local btnB = DetailButton(function()
        if menu.section == "ammo" then return "DROP ALL" end
        return "DROP"
    end, false, function(item)
        if not item then return end
        if menu.section == "ammo" then
            menu:DropAmmo(item, true)
        elseif menu.section == "attachments" and CanDrop() then
            RunConsoleCommand("ZB_AttachDrop", item.key)
        end
    end)

    -- ammo count slider (ammo section only)
    local SLIDER_PAD = S(22)
    local slider = vgui.Create("DButton", detail)
    slider:SetText("")
    slider:SetSize(RW - SLIDER_PAD * 2, S(34))
    local dragging = false
    local function SliderMax()
        local item = menu:GetSelected()
        return math.max(2, item and item.count or 60)
    end
    local function SetFrac(self, x)
        local x1 = self:GetWide() - S(64)
        local frac = math.Clamp(x / x1, 0, 1)
        menu.dropCount = math.Round(1 + frac * (SliderMax() - 1))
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
        local max = SliderMax()
        local count = math.Clamp(menu.dropCount, 1, max)
        local frac = (count - 1) / (max - 1)
        local x1 = w - S(64)
        surface.SetDrawColor(255, 255, 255, 36)
        surface.DrawRect(0, h / 2, x1, 3)
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(0, h / 2, x1 * frac, 3)
        surface.SetDrawColor(237, 237, 237, 255)
        surface.DrawRect(x1 * frac - S(5), h / 2 - S(10), S(10), S(24))
        Text(tostring(count), "ZC_Inv_Big", w, h / 2 + S(1), col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    function detail:PerformLayout(w, h)
        local by = h - S(24) - S(46)
        btnA:SetPos(SLIDER_PAD, by)
        btnB:SetPos(SLIDER_PAD + S(190) + S(18), by)
        slider:SetPos(SLIDER_PAD, by - S(66))
    end

    function detail:Think()
        local sec = menu.section
        local item = menu:GetSelected()
        btnA:SetVisible(item ~= nil)
        btnB:SetVisible(item ~= nil and (sec == "ammo" or sec == "attachments"))
        slider:SetVisible(item ~= nil and sec == "ammo")
    end

    local function WrapText(str, font, maxW)
        surface.SetFont(font)
        local lines, line = {}, ""
        for word in string.gmatch(str, "%S+") do
            local try = line == "" and word or (line .. " " .. word)
            if surface.GetTextSize(try) > maxW and line ~= "" then
                lines[#lines + 1] = line
                line = word
            else
                line = try
            end
        end
        if line ~= "" then lines[#lines + 1] = line end
        return lines
    end

    function detail:Paint(w, h)
        surface.SetDrawColor(14, 14, 16, 242)
        surface.DrawRect(0, 0, w, h)
        Outline(0, 0, w, h, Color(255, 255, 255, 30))
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(0, 0, S(80), S(3))

        local sec = menu.section
        local item = menu:GetSelected()
        if not item then
            Text("NOTHING SELECTED", "ZC_Inv_Small", w / 2, h / 2, col_dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end

        local pad = S(22)
        local mat = item.iconMat or IconMaterial(item.icon)

        if sec == "equipment" then
            Text("[ WORN ]", "ZC_Inv_Small", w / 2, S(30), col_dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            local cardH = S(190)
            local figH = h - cardH - S(66) - S(30)
            local figTop = S(52)
            local fcx = w * 0.40
            local hot = {}
            if item.armor then
                for _, part in ipairs(PLACEMENT_PARTS[string.lower(item.category)] or {}) do hot[part] = true end
            end
            DrawFigure(fcx, figTop, figH, hot)

            -- a label for every worn piece, pushed apart so they never overlap
            local labels = {}
            for _, it in ipairs(menu.data.equipment or {}) do
                local anchor = it.armor and PLACEMENT_ANCHOR[string.lower(it.category)]
                if anchor then labels[#labels + 1] = { it = it, a = anchor } end
            end
            table.sort(labels, function(a, b) return a.a[2] < b.a[2] end)
            local lastY = -9999
            local boxW, boxH = S(112), S(28)
            for _, lb in ipairs(labels) do
                local ax, ay = fcx + lb.a[1] * figH, figTop + lb.a[2] * figH
                local ly = math.max(ay, lastY + boxH + S(4))
                lastY = ly
                local lx = w - pad - boxW
                local sel = lb.it == item
                surface.SetDrawColor(255, 74, 43, sel and 255 or 150)
                surface.DrawLine(ax, ay, lx, ly)
                surface.DrawRect(ax - 3, ay - 3, 6, 6)
                surface.SetDrawColor(col_black)
                surface.DrawRect(lx, ly - boxH / 2, boxW, boxH)
                Outline(lx, ly - boxH / 2, boxW, boxH, sel and Color(255, 74, 43, 255) or Color(255, 255, 255, 100))
                Text(lb.a[3], "ZC_Inv_Small", lx + boxW / 2, ly, col_text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end

            -- the item card
            local cy = h - cardH - S(8)
            surface.SetDrawColor(255, 255, 255, 36)
            surface.DrawRect(pad, cy, w - pad * 2, 1)
            Text(FitText(item.name, "ZC_Inv_Title", w - pad * 2 - S(90)), "ZC_Inv_Title", pad, cy + S(30), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            Text(item.armor and "WORN" or "CARRIED", "ZC_Inv_Small", w - pad, cy + S(30), col_sig, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

            local maxs = StatMax()
            local stats = {}
            if item.armor then stats[#stats + 1] = { "PROTECTION", (item.protection or 0) / maxs[1], string.format("%.1f", item.protection or 0) } end
            stats[#stats + 1] = { "MASS", (item.mass or 0) / maxs[2], string.format("%.1f", item.mass or 0) }
            for i, st in ipairs(stats) do
                local yy = cy + S(62) + (i - 1) * S(28)
                Text(st[1], "ZC_Inv_Tiny", pad, yy, col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                local bx, bw = pad + S(110), w - pad * 2 - S(110) - S(60)
                surface.SetDrawColor(255, 255, 255, 24)
                surface.DrawRect(bx, yy - S(4), bw, S(8))
                surface.SetDrawColor(255, 74, 43, 255)
                surface.DrawRect(bx, yy - S(4), bw * math.Clamp(st[2], 0, 1), S(8))
                Text(st[3], "ZC_Inv_Cat", w - pad, yy, col_text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        elseif sec == "ammo" then
            Text(FitText(item.name, "ZC_Inv_Title", w - pad * 2), "ZC_Inv_Title", pad, S(36), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            Text(string.format("AMMUNITION  /  %d ROUNDS  /  %.1f WT", item.count, item.mass), "ZC_Inv_Tiny", pad, S(64), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

            -- ten cartridges: the share that would be dropped is lit
            local boxY, boxH = S(88), S(150)
            surface.SetDrawColor(26, 26, 28, 255)
            surface.DrawRect(pad, boxY, w - pad * 2, boxH)
            local count = math.Clamp(menu.dropCount, 1, item.count)
            local lit = math.Clamp(math.ceil(10 * count / item.count), 1, 10)
            local cell = (w - pad * 2) / 10
            local isz = math.min(cell - S(8), S(44))
            for i = 0, 9 do
                local cx = pad + i * cell + (cell - isz) / 2
                if mat then
                    DrawIcon(mat, cx, boxY + S(34), isz, i < lit and 235 or 45)
                else
                    surface.SetDrawColor(237, 237, 237, i < lit and 220 or 40)
                    surface.DrawRect(cx + isz * 0.3, boxY + S(34), isz * 0.4, isz)
                end
            end
            Text(string.format("DROPPING %d OF %d", count, item.count), "ZC_Inv_Tiny", w / 2, boxY + boxH - S(24), col_dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            Text("DROP COUNT", "ZC_Inv_Tiny", pad, h - S(24) - S(46) - S(66) - S(14), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        elseif sec == "attachments" then
            Text(FitText(item.name, "ZC_Inv_Title", w - pad * 2), "ZC_Inv_Title", pad, S(36), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            Text(item.category .. (item.onWeapon and "  /  ON WEAPON" or "  /  CARRIED"), "ZC_Inv_Tiny", pad, S(64), item.onWeapon and col_sig or col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

            local boxY, boxH = S(88), S(190)
            surface.SetDrawColor(26, 26, 28, 255)
            surface.DrawRect(pad, boxY, w - pad * 2, boxH)
            if mat then DrawIcon(mat, w / 2 - S(80), boxY + (boxH - S(160)) / 2, S(160)) end

            local lines = WrapText("Left click puts it on the weapon in your hands, right click takes it off again.", "ZC_Inv_Sub", w - pad * 2)
            for i, line in ipairs(lines) do
                Text(line, "ZC_Inv_Sub", pad, boxY + boxH + S(28) + (i - 1) * S(22), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        else
            Text(FitText(item.name, "ZC_Inv_Title", w - pad * 2), "ZC_Inv_Title", pad, S(36), col_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            local trail = #menu.subStack > 0 and (string.upper(tostring(menu.subTitles[#menu.subTitles] or "")) .. "  /  ") or ""
            Text(trail .. (item.category or "ACTION"), "ZC_Inv_Tiny", pad, S(64), col_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

            if mat then
                local boxY, boxH = S(88), S(190)
                surface.SetDrawColor(26, 26, 28, 255)
                surface.DrawRect(pad, boxY, w - pad * 2, boxH)
                DrawIcon(mat, w / 2 - S(80), boxY + (boxH - S(160)) / 2, S(160))
            end
        end
    end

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

        self.visible = items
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
        self.subTitles[#self.subStack] = self.pendingTitle or "MENU"
        self.subPushed = true
        self.section = "actions"
        self.filter = ""
        self.selUid = nil
        self.sig = nil
        self:Rebuild()
    end

    function menu:PopSub()
        self.subStack[#self.subStack] = nil
        self.subTitles[#self.subTitles] = nil
        self.subPushed = true
        self.selUid = nil
        self.sig = nil
        self:Rebuild()
    end

    function menu:SetSection(id)
        if self.section == id then return end
        if IsPaining() and id ~= "actions" then return end
        self.section = id
        self.sortKey = nil
        self.sortAsc = true
        self.selUid = nil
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
    detail:InvalidateLayout(true)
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
