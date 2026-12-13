hg.Appearance = hg.Appearance or {}
local APmodule = hg.Appearance
local PANEL = {}

local colors = {}
colors.secondary = Color(26,26,28,195)
colors.mainText = Color(255,255,255,255)
colors.secondaryText = Color(45,45,45,125)
colors.selectionBG = Color(58,58,60,225)
colors.highlightText = Color(255,74,43)
colors.presetBG = Color(26,26,28,220)
colors.presetBorder = Color(80,78,76,255)
colors.presetHover = Color(50,50,52,240)
colors.scrollbarBG = Color(20,20,21,200)
colors.scrollbarGrip = Color(70,68,66,255)
colors.scrollbarGripHover = Color(255,74,43,255)
colors.scrollbarBorder = Color(100,98,96,200)
colors.previewBorder = Color(255,74,43,255)

local presetsDir = "zcity/appearances/presets/"
local SOUND_APPEARANCE_SUCCESS = "ui/rem_success.wav"

-- the preset keeps everything of the look: clothes, colour, accessories in their six slots, bodygroups, and the
-- accessory tunings / skins (they live in ABodygroups)
local function SavePreset(strName, tblAppearance)
    file.CreateDir(presetsDir)
    local copy = table.Copy(tblAppearance)
    copy.ABodygroups = istable(copy.ABodygroups) and copy.ABodygroups or {}
    copy.AAttachments = hg.Appearance.NormalizeAttachments and hg.Appearance.NormalizeAttachments(copy.AAttachments) or copy.AAttachments
    file.Write(presetsDir .. strName .. ".json", util.TableToJSON(copy, true))
end

local function LoadPreset(strName)
    if not file.Exists(presetsDir .. strName .. ".json", "DATA") then return nil end
    local at = util.JSONToTable(file.Read(presetsDir .. strName .. ".json", "DATA"))
    -- older presets only have three accessory slots: fill the rest so Face 2 / Hat 2 / Body 2 work
    if istable(at) and hg.Appearance.NormalizeAttachments then at.AAttachments = hg.Appearance.NormalizeAttachments(at.AAttachments) end
    return at
end

local function GetPresetList()
    file.CreateDir(presetsDir)
    local files = file.Find(presetsDir .. "*.json", "DATA")
    local presets = {}
    for _, f in ipairs(files or {}) do
        table.insert(presets, string.StripExtension(f))
    end
    return presets
end

local function DeletePreset(strName)
    if file.Exists(presetsDir .. strName .. ".json", "DATA") then
        file.Delete(presetsDir .. strName .. ".json")
        return true
    end
    return false
end

hg.Appearance.SavePreset = SavePreset
hg.Appearance.LoadPreset = LoadPreset
hg.Appearance.GetPresetList = GetPresetList
hg.Appearance.DeletePreset = DeletePreset

local modelsPrecached = false
local function PrecacheAccessoryModels()
    if modelsPrecached then return end
    modelsPrecached = true
    
    timer.Simple(0.1, function()
        if APmodule.PlayerModels then
            for _, sexModels in SortedPairs(APmodule.PlayerModels) do
                for _, modelData in SortedPairs(sexModels) do
                    if modelData.mdl then
                        util.PrecacheModel(modelData.mdl)
                    end
                end
            end
        end
        
        if hg.Accessories then
            for _, accessory in SortedPairs(hg.Accessories) do
                if accessory.model then
                    util.PrecacheModel(accessory.model)
                end
            end
        end
    end)
end


hook.Add("InitPostEntity", "HG_PrecacheAppearanceModels", function()
    timer.Simple(5, PrecacheAccessoryModels)
end)

hg.Appearance.PrecacheModels = PrecacheAccessoryModels


local function CreateStyledScrollPanel(parent)
    local scroll = vgui.Create("DScrollPanel", parent)
    
    local sbar = scroll:GetVBar()
    sbar:SetWide(ScreenScale(4))
    sbar:SetHideButtons(true)
    
    function sbar:Paint(w, h)
        draw.RoundedBox(4, 0, 0, w, h, colors.scrollbarBG)
        surface.SetDrawColor(colors.scrollbarBorder)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end
    
    function sbar.btnGrip:Paint(w, h)
        local col = self:IsHovered() and colors.scrollbarGripHover or colors.scrollbarGrip
        draw.RoundedBox(4, 2, 2, w - 4, h - 4, col)
        surface.SetDrawColor(colors.scrollbarBorder)
        surface.DrawOutlinedRect(2, 2, w - 4, h - 4, 1)
    end
    
    return scroll
end

local clr_ico, clr_menu = Color(26, 26, 28, 255), Color(11, 11, 12, 250)
local function CreateStyledAccessoryMenu(parent, title)
    local menu = vgui.Create("DFrame")
    menu:SetTitle(title or "")
    menu:SetSize(ScreenScale(90), ScreenScale(140))
    local cx,cy = input.GetCursorPos()
    menu:SetPos(cx,cy)
    menu:MakePopup()
    menu:SetDraggable(false)
    menu:ShowCloseButton(false)
    
    menu.CurrentPreviewIcon = nil  
    
    function menu:Paint(w, h)
        draw.RoundedBox(8, 0, 0, w, h, clr_menu)
        surface.SetDrawColor(colors.scrollbarBorder)
        surface.DrawOutlinedRect(0, 0, w, h, 2)

        draw.RoundedBoxEx(8, 0, 0, w, ScreenScale(10), colors.secondary, true, true, false, false)
        surface.SetDrawColor(colors.scrollbarBorder)
        surface.DrawLine(0, ScreenScale(10), w, ScreenScale(10))
    end

    local scroll = CreateStyledScrollPanel(menu)
    scroll:Dock(FILL)
    scroll:DockMargin(ScreenScale(2), ScreenScale(2), ScreenScale(2), ScreenScale(2))

    local iconLayout = vgui.Create("DIconLayout", scroll)
    iconLayout:Dock(TOP)
    iconLayout:SetSpaceX(ScreenScale(2))
    iconLayout:SetSpaceY(ScreenScale(2))

    menu.IconLayout = iconLayout
    menu.ScrollPanel = scroll

    function menu:AddAccessoryIcon(model, accessorKey, accessoryData, onSelect, onRightClick, isPreview)
        local ico = vgui.Create("DPanel", self.IconLayout)
        local icoSize = ScreenScale(36)
        ico:SetSize(icoSize, icoSize)
        ico.Accessor = accessorKey
        ico.bIsHovered = false
        ico.IsPreviewing = false

        local spawnIcon = vgui.Create( "DModelPanel", ico )
        spawnIcon:Dock(FILL)
        spawnIcon:DockMargin(2,2,2,2)
        spawnIcon:SetModel(model or "models/error.mdl")
        spawnIcon:SetTooltip(string.NiceName(accessoryData and accessoryData.name or accessorKey))
        spawnIcon:SetFOV(15)
        spawnIcon:SetLookAt( accessoryData.vpos or Vector(0,0,0) )
        function spawnIcon:PreDrawModel(ent)
            if accessoryData.bSetColor then
                local colorDraw = accessoryData.vecColorOveride or ( lply.GetPlayerColor and lply:GetPlayerColor() or lply:GetNWVector("PlayerColor",Vector(1,1,1)) )
                render.SetColorModulation( colorDraw[1],colorDraw[2],colorDraw[3] )
            end
        end

        function spawnIcon:PostDrawModel(ent)
            if accessoryData.bSetColor then
                render.SetColorModulation( 1, 1, 1 )
            end
        end
        timer.Simple(0,function()
            if not IsValid(spawnIcon) or not IsValid(spawnIcon.Entity) then return end
            spawnIcon.Entity:SetSkin((isfunction(accessoryData.skin) and accessoryData.skin()) or (accessoryData.skin or 0))
            spawnIcon.Entity:SetBodyGroups(accessoryData.bodygroups or "0000000")
            if accessoryData.SubMat then
                spawnIcon.Entity:SetSubMaterial( 0, accessoryData.SubMat )
            end
        end)

        function spawnIcon:DoClick()
            if onSelect then onSelect(accessorKey) end
            surface.PlaySound("player/clothes_generic_foley_0"..math.random(5)..".wav")
            menu:Close()
        end
        
        function spawnIcon:Think()
            if onRightClick and self:IsHovered() then
                ico.IsPreviewing = true

                if ico.IsPreviewing then
                    menu.CurrentPreviewIcon = ico
                else
                    menu.CurrentPreviewIcon = nil
                end

                onRightClick(accessorKey, ico.IsPreviewing)
            end
        end

        function ico:Paint(w, h)
            draw.RoundedBox(4, 0, 0, w, h, clr_ico)
        end

        function ico:Think()
            self.bIsHovered = vgui.GetHoveredPanel() == self or vgui.GetHoveredPanel() == spawnIcon
        end

        return ico
    end
    
    function menu:AddNoneOption(onSelect)
        local ico = vgui.Create("DPanel", self.IconLayout)
        local icoSize = ScreenScale(36)
        ico:SetSize(icoSize, icoSize)
        ico.Accessor = "none"
        ico.bIsHovered = false
        
        function ico:Paint(w, h)
            local borderCol = self.bIsHovered and colors.scrollbarGripHover or colors.scrollbarBorder
            draw.RoundedBox(4, 0, 0, w, h, Color(26, 26, 28, 255))
            surface.SetDrawColor(borderCol)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
            
            surface.SetDrawColor(colors.highlightText)
            local margin = ScreenScale(8)
            surface.DrawLine(margin, margin, w - margin, h - margin)
            surface.DrawLine(w - margin, margin, margin, h - margin)
            
            draw.SimpleText("None", "DermaDefault", w/2, h - ScreenScale(4), colors.mainText, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        end
        
        function ico:Think()
            self.bIsHovered = vgui.GetHoveredPanel() == self
        end
        
        function ico:OnMousePressed(mc)
            if mc == MOUSE_LEFT then
                if onSelect then onSelect("none") end
                surface.PlaySound("player/clothes_generic_foley_0"..math.random(5)..".wav")
                menu:Close()
            end
        end
        
        function ico:OnCursorEntered()
            self:SetCursor("hand")
        end
        
        return ico
    end
    
    return menu
end

function PANEL:SetAppearance( tAppearacne )
    self.AppearanceTable = tAppearacne
end

function PANEL:CallbackAppearance()

end

function PANEL:First( ply )
    self:AlphaTo( 255, 0.2, 0.1, nil )

    if self.PostInit then
        self:PostInit()
    end
end

local sizeX, sizeY = ScrW() * 1, ScrH() * 1

local function MenuUnit(num)
    return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

-- ---------------------------------------------------------------------------
-- Look shared with the main esc menu (slanted dark panels, numbered bars)
-- ---------------------------------------------------------------------------
local UI_FONT = "Arial" -- change to any font installed on your clients
local SLOPE = 90 / 1080 -- same lean as the main menu (0 = straight edges)

local function S(n)
    return math.floor(n * ScrH() / 1080 + 0.5)
end

local function CreateAppearanceFonts()
    local function make(name, size, weight)
        surface.CreateFont(name, {
            font = UI_FONT,
            size = S(size),
            weight = weight,
            antialias = true,
            extended = true
        })
    end
    make("ZC_AP_Title", 34, 600)
    make("ZC_AP_Item", 23, 500)
    make("ZC_AP_Card", 18, 600)
    make("ZC_AP_Tab", 28, 500)
    make("ZC_AP_Small", 17, 500)
    make("ZC_AP_Tiny", 14, 400)
end
hook.Add("OnScreenSizeChanged", "ZCity_Appearance_UIFonts", CreateAppearanceFonts)
CreateAppearanceFonts()

-- palette from the logo sheet: warm black #0B0B0C, ink #1A1A1C, paper #EDEDED, signal red #FF4A2B
local ap_panel = Color(11, 11, 12, 248)
local ap_text = Color(237, 237, 237)
local ap_text_dim = Color(154, 152, 148)

local function DrawSlanted(x, y, w, h)
    draw.NoTexture()
    surface.DrawPoly({
        {x = x, y = y},
        {x = x + w, y = y},
        {x = x + w + SLOPE * h, y = y + h},
        {x = x, y = y + h}
    })
end


-- ---------------------------------------------------------------------------
-- CS:GO gloves (addon "[Z-CITY] CSGO GLOVES")
-- They are not body groups: the addon draws a separate glove model over the hands and hooks itself into the
-- OLD editor panel, which this menu replaced. So this menu talks to the addon directly (global ZCGloves):
-- the cards use its icons and the preview models get its drawing code attached.
-- ---------------------------------------------------------------------------
local gloveIcons = {}
local function GloveIcon(variant)
    local icon = gloveIcons[variant.id]
    if icon == nil then
        local mat = Material("zcity_csgo_gloves/icons/" .. variant.id .. ".png", "smooth mips")
        icon = (mat and not mat:IsError()) and mat or false
        gloveIcons[variant.id] = icon
    end
    return icon or nil
end

local function CsgoVariant(name)
    local ZCG = ZCGloves
    return ZCG and ZCG.ByName and ZCG.ByName[name] or nil
end

-- the glove a preview should show: the one hovered in the CS:GO tab, else the one in the appearance it displays
function hg.StaticGetGloveVariant(viewer)
    local card = hg.StaticGlovePreviewCard
    if hg.StaticGlovePreview and IsValid(card) and card:IsHovered() then
        return hg.StaticGlovePreview
    end
    hg.StaticGlovePreview = nil

    local appearance = IsValid(viewer) and viewer.AppearanceTable
    local groups = istable(appearance) and appearance.ABodygroups
    local name = istable(groups) and groups.HANDS
    return name and CsgoVariant(name) or nil
end

-- puts the bodygroups of the model itself (sheet, pants, shoes...) back after the gloves addon touched the bodygroups
local function ReapplyModelBodygroups(ent, appearance)
    local chosen = istable(appearance) and appearance.ABodygroups
    if not istable(chosen) or not IsValid(ent) then return end
    for _, bg in ipairs(ent:GetBodyGroups()) do
        local want = bg.name and string.lower(bg.name) ~= "hands" and chosen[bg.name]
        if isstring(want) then
            for i = 0, #bg.submodels do
                if bg.submodels[i] == want then
                    if ent:GetBodygroup(bg.id) ~= i then ent:SetBodygroup(bg.id, i) end
                    break
                end
            end
        end
    end
end

-- same drawing steps the addon's own editor integration uses (cl_editor.lua), attached to any DModelPanel
function hg.StaticAttachGloves(viewer, getVariant)
    local ZCG = ZCGloves
    if not IsValid(viewer) then return end
    viewer.StaticGloveGetter = getVariant
    if viewer.StaticGlovesAttached then return end
    if not (ZCG and ZCG.DrawGlove and ZCG.Wearing and ZCG.States and ZCG.GiveBack) then return end
    viewer.StaticGlovesAttached = true

    local layout, preDraw, postDraw = viewer.LayoutEntity, viewer.PreDrawModel, viewer.PostDrawModel
    local broken = false

    local function variantOf()
        local get = viewer.StaticGloveGetter
        return get and get() or nil
    end

    local function guard(fn, ent)
        if broken then return end
        local ok, err = pcall(fn, ent)
        if not ok then
            broken = true
            ErrorNoHalt("[Static] CS:GO glove preview switched off: " .. tostring(err) .. "\n")
        end
    end

    -- the hands go only while a glove really is drawn over them
    local function gloveOn(ent)
        if not IsValid(ent) then return nil end
        local variant = variantOf()
        if not variant or not ZCG.HasModel(variant.model) then
            ZCG.GiveBack(ent)
            return nil
        end
        local state = ZCG.States[ent]
        if not state or not state.drawn then return nil end
        return variant, state
    end

    local function onLayout(ent)
        local variant = gloveOn(ent)
        if not variant then return end
        local slot, _, _, more = ZCG.Wearing(ent, variant)
        if slot then
            ent:SetSubMaterial(slot, ZCG.HideMaterial())
            ZCG.NoteHidden(ent, slot)
        end
        for _, other in ipairs(more or {}) do
            ent:SetSubMaterial(other, ZCG.HideMaterial())
            ZCG.NoteHidden(ent, other)
        end
    end

    local function onBefore(ent)
        local variant, state = gloveOn(ent)
        if not variant then return end
        local _, _, bones = ZCG.Wearing(ent, variant)
        if not bones then return end
        ent:SetupBones()
        state.shrunk = ZCG.ShrinkHands(ent, state)
    end

    local function onAfter(ent)
        local state = IsValid(ent) and ZCG.States[ent]
        if state then ZCG.GrowHands(ent, state) end
    end

    local function onDraw(ent)
        if not IsValid(ent) then return end
        local variant = variantOf()
        if variant then
            local _, fingers = ZCG.Wearing(ent, variant)
            local state = ZCG.States[ent]
            if state then state.shrunk = false end
            ZCG.DrawGlove(ent, variant, fingers)
        else
            ZCG.ClearGlove(ent)
        end
    end

    viewer.LayoutEntity = function(self, ent, ...)
        local result
        if isfunction(layout) then result = layout(self, ent, ...) end
        if not broken and IsValid(ent) and istable(self.AppearanceTable) and ZCG.FixBodygroups then
            pcall(ZCG.FixBodygroups, ent, self.AppearanceTable)
        end
        if IsValid(ent) then pcall(ReapplyModelBodygroups, ent, self.AppearanceTable) end
        guard(onLayout, ent)
        return result
    end

    viewer.PreDrawModel = function(self, ent, ...)
        local result = true
        if isfunction(preDraw) then result = preDraw(self, ent, ...) end
        if result ~= false then guard(onBefore, ent) end
        return result
    end

    viewer.PostDrawModel = function(self, ent, ...)
        guard(onAfter, ent)
        local result
        if isfunction(postDraw) then result = postDraw(self, ent, ...) end
        guard(onDraw, ent)
        return result
    end
end

-- Camera presets for the big previews on each card.
-- fov is horizontal, dist is the camera distance, z is the height the camera looks at.
local CARD_VIEWS = {
    body  = {fov = 32, dist = 150, z = 37},
    torso = {fov = 26, dist = 105, z = 49},
    legs  = {fov = 28, dist = 110, z = 27},
    boots = {fov = 24, dist = 70,  z = 10},
    hands = {fov = 26, dist = 80,  z = 34},
    face  = {fov = 18, dist = 62,  z = 64},
}


local gradient_d = surface.GetTextureID("vgui/gradient-d")
local gradient_l = surface.GetTextureID("vgui/gradient-l")
local gradient_r = surface.GetTextureID("vgui/gradient-r")

local appearance_color_white = Color(255,255,255,240)
local appearance_color_text = Color(225,225,225)
local appearance_color_text_dim = Color(160,160,160)
local appearance_color_dim = Color(60,60,60,180)
local appearance_clr_1 = Color(100,100,100,35)
local appearance_clr_verygray = Color(10,10,12,235)
local appearance_gradient_right = Color(18,18,18,65)
local appearance_preview_shift_x = 230
local appearance_preview_shift_y = 140
local appearance_name_width = 360
local appearance_preview_move_time = 0.25
local appearance_preview_fov = 13 -- lower = bigger character
local appearance_preview_cam_pos = Vector(118, 0, 64)
local appearance_preview_look_ang = Angle(11, 180, 0)
local appearance_selector_width = 400
local appearance_preview_selector_shift_x = 60
local appearance_name_fade_speed = 0.18
local appearance_return_move_time = 0.32
local appearance_header_height = 70
local appearance_panel_slide_speed = 8
local appearance_unsaved_box_width = 420
local appearance_unsaved_box_height = 170
local appearance_unsaved_button_width = 140
local appearance_unsaved_button_height = 34
local appearance_unsaved_message = "You havent saved your changes."
local appearance_unsaved_fade_in_time = 0.12
local appearance_unsaved_fade_out_time = 0.1
local appearance_unsaved_box_rise = 10

local ATTACHMENT_SLOTS = 6 -- 1 hat, 2 face, 3 body, 4 hat 2, 5 face 2, 6 body 2

local function BuildComparableAppearanceTable(tblAppearance)
    local appearance = table.Copy(tblAppearance or {})
    appearance.AAttachments = appearance.AAttachments or {}
    for i = 1, ATTACHMENT_SLOTS do
        appearance.AAttachments[i] = appearance.AAttachments[i] or "none"
    end
    appearance.AClothes = appearance.AClothes or {}
    appearance.ABodygroups = appearance.ABodygroups or {}
    if IsColor(appearance.AColor) then
        appearance.AColor = {
            r = appearance.AColor.r,
            g = appearance.AColor.g,
            b = appearance.AColor.b,
            a = appearance.AColor.a
        }
    elseif istable(appearance.AColor) then
        appearance.AColor = {
            r = appearance.AColor.r or appearance.AColor[1] or 255,
            g = appearance.AColor.g or appearance.AColor[2] or 255,
            b = appearance.AColor.b or appearance.AColor[3] or 255,
            a = appearance.AColor.a or appearance.AColor[4] or 255
        }
    else
        appearance.AColor = {
            r = 255,
            g = 255,
            b = 255,
            a = 255
        }
    end
    return appearance
end

local function AppearanceValueEqual(a, b)
    if istable(a) and istable(b) then
        for k, v in pairs(a) do
            if not AppearanceValueEqual(v, b[k]) then
                return false
            end
        end
        for k, v in pairs(b) do
            if not AppearanceValueEqual(v, a[k]) then
                return false
            end
        end
        return true
    end
    return a == b
end

local function CreateAppearanceTextButton(pParent, strTitle, fnClick, fnIsActive, bNoNumber)
    local btn = vgui.Create("DButton", pParent)
    if pParent.IsSidebar and not bNoNumber then
        pParent.NumberCount = (pParent.NumberCount or 0) + 1
        btn.Number = pParent.NumberCount
    end
    btn:SetText("")
    btn:SetCursor("hand")
    btn:Dock(TOP)
    btn:SetTall(S(40))
    btn:DockMargin(S(36), 0, 0, S(5))
    btn.HoverLerp = 0
    btn.ActiveLerp = 0
    btn.Root = pParent.SidebarRoot or pParent

    function btn:DoClick()
        surface.PlaySound("ui/rem_select.wav")
        if fnClick then
            fnClick()
        end
    end

    function btn:OnCursorEntered()
        surface.PlaySound("ui/rem_hover.wav")
    end

    function btn:Think()
        self.HoverLerp = LerpFT(0.25, self.HoverLerp or 0, self:IsHovered() and 1 or 0)
        self.ActiveLerp = LerpFT(0.2, self.ActiveLerp or 0, (fnIsActive and fnIsActive()) and 1 or 0)
    end

    function btn:Paint(w, h)
        -- right edge follows the slanted edge of the sidebar
        local rx, ry = self.Root:LocalToScreen(0, 0)
        local sx, sy = self:LocalToScreen(0, 0)
        local lx, ly = sx - rx, sy - ry
        local wTop = (self.Root.EdgeTop or w) + SLOPE * ly - S(19) - lx

        local hl = math.max(self.HoverLerp or 0, (self.ActiveLerp or 0) * 0.85)
        surface.SetDrawColor(Lerp(hl, 26, 50), Lerp(hl, 26, 50), Lerp(hl, 28, 52), 238)
        DrawSlanted(0, 0, wTop, h)
        if hl > 0.01 then
            surface.SetDrawColor(255, 74, 43, 255 * hl)
            surface.DrawRect(0, 0, S(3), h)
        end

        local v = Lerp(hl, 205, 255)
        local textX = S(22)
        if self.Number then
            draw.SimpleText(string.format("%02d", self.Number), "ZC_AP_Tiny", S(20), h / 2, ap_text_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            textX = S(58)
        end
        draw.SimpleText(string.upper(strTitle), "ZC_AP_Item", textX, h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        return true
    end

    return btn
end

local function CreateAppearanceInfoRow(pParent, strTitle, fnValue)
    local row = vgui.Create("DPanel", pParent)
    row:Dock(TOP)
    row:SetTall(MenuUnit(56))
    row:DockMargin(MenuUnit(10), MenuUnit(4), MenuUnit(10), MenuUnit(4))
    row.Paint = function(self, w, h)
        surface.SetDrawColor(20, 20, 23, 120)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(appearance_color_white.r, appearance_color_white.g, appearance_color_white.b, 90)
        surface.DrawRect(0, h - MenuUnit(1), w, MenuUnit(1))
        draw.SimpleText(strTitle, "ZCity_Menu_Settings_Small", MenuUnit(12), MenuUnit(8), appearance_color_text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(fnValue(), "ZCity_Menu_Settings_Tiny", MenuUnit(12), MenuUnit(31), appearance_color_text_dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end
    return row
end


-- ---------------------------------------------------------------------------
-- The page (Static UI "Customize" mockup)
--
-- It is a docked page of the esc menu: the selector stays on the left, this panel sits next to it, and the character
-- stands on the right of it and can be dragged to turn. Tabs on top, 4 x 2 cards per page, player colour at the bottom.
-- ---------------------------------------------------------------------------
local CARD_COLS = 5
local CARD_ROWS = 2
local PER_PAGE = CARD_COLS * CARD_ROWS

local PLAYER_COLOURS = {
    Color(255, 255, 255), Color(200, 200, 204), Color(150, 150, 156), Color(96, 96, 102), Color(52, 52, 58),
    Color(176, 52, 52), Color(205, 120, 52), Color(214, 190, 76), Color(76, 150, 86), Color(64, 120, 176),
    Color(120, 84, 170), Color(205, 120, 160),
}

-- camera of the character preview (same numbers as the main menu for the full body, closer for head / feet)
-- seen = how many game units, top to bottom, fit in the picture (the fov follows from the size of the preview, so the
-- whole character is always inside the picture and nothing is cut off)
local PREVIEW_VIEWS = {
    full = {pos = Vector(100, 0, 55), ang = Angle(11, 180, 0), seen = 94},
    head = {pos = Vector(100, 0, 66), ang = Angle(0, 180, 0), seen = 46},
    feet = {pos = Vector(100, 0, 14), ang = Angle(0, 180, 0), seen = 54},
}

local function CreatePageFonts()
    local function make(name, size, weight)
        surface.CreateFont(name, {font = UI_FONT, size = S(size), weight = weight, antialias = true, extended = true})
    end
    make("ZC_AP2_Tab", 15, 700)
    make("ZC_AP2_Sub", 14, 700)
    make("ZC_AP2_Card", 19, 600)
    make("ZC_AP2_Cap", 12, 700)
    make("ZC_AP2_Hint", 13, 700)
    make("ZC_AP2_Showcase", 64, 800)
end
hook.Add("OnScreenSizeChanged", "Static_AppearancePageFonts", CreatePageFonts)
CreatePageFonts()

local gradDown = Material("vgui/gradient-d")

local function FirstLine(str)
    return str and string.match(str, "^[^\n]*") or nil
end

local function DrawTriangle(cx, cy, size, pointRight, col)
    draw.NoTexture()
    surface.SetDrawColor(col)
    local d = pointRight and 1 or -1
    local pts = {
        {x = cx - d * size * 0.5, y = cy - size * 0.6},
        {x = cx + d * size * 0.5, y = cy},
        {x = cx - d * size * 0.5, y = cy + size * 0.6},
    }
    surface.DrawPoly(pts)
    surface.DrawPoly({pts[3], pts[2], pts[1]}) -- DrawPoly only fills one winding
end

local function CircleOutline(cx, cy, r, col, thick)
    surface.SetDrawColor(col)
    local segs = 56
    for t = 0, (thick or 1) - 1 do
        local rr = r - t
        local px, py = cx + rr, cy
        for i = 1, segs do
            local a = (i / segs) * math.pi * 2
            local x, y = cx + math.cos(a) * rr, cy + math.sin(a) * rr
            surface.DrawLine(px, py, x, y)
            px, py = x, y
        end
    end
end

-- centred pager: (<) PAGE n / N (>), each arrow inside a circle outline
-- getState() -> page, pageCount ; go(delta) changes the page
local PAGER_H = 72
local function BuildPager(footer, K, getState, go, leftText)
    local U, c = K.U, K.c
    local size = U(52)

    local function Arrow(pointRight, delta)
        local btn = vgui.Create("DButton", footer)
        btn:SetText("")
        btn:SetCursor("hand")
        btn:SetSize(size, size)
        btn.Paint = function(this, w, h)
            local page, count = getState()
            local usable = (delta < 0 and page > 1) or (delta > 0 and page < count)
            local hot = usable and this:IsHovered()
            local a = usable and (hot and 255 or 200) or 70
            if hot then
                draw.NoTexture()
                surface.SetDrawColor(255, 74, 43, 30)
                local pts = {}
                for i = 0, 31 do
                    local ang = (i / 32) * math.pi * 2
                    pts[#pts + 1] = {x = w / 2 + math.cos(ang) * (w / 2 - 2), y = h / 2 + math.sin(ang) * (h / 2 - 2)}
                end
                surface.DrawPoly(pts)
                local rev = {}
                for i = #pts, 1, -1 do rev[#rev + 1] = pts[i] end
                surface.DrawPoly(rev)
            end
            draw.NoTexture()
            local rc, gc, bc = 255, 255, 255
            if hot then rc, gc, bc = 255, 74, 43 end
            CircleOutline(w / 2, h / 2, w / 2 - 2, Color(rc, gc, bc, a), 2)
            DrawTriangle(w / 2 + (pointRight and U(2) or -U(2)), h / 2, U(18), pointRight, Color(rc, gc, bc, a))
            return true
        end
        btn.DoClick = function()
            local page, count = getState()
            if math.Clamp(page + delta, 1, count) ~= page then
                surface.PlaySound("ui/rem_select.wav")
                go(delta)
            end
        end
        return btn
    end
    local prevButton, nextButton = Arrow(false, -1), Arrow(true, 1)

    local textHalf = U(95)
    footer.PerformLayout = function(this, w, h)
        prevButton:SetPos(w / 2 - textHalf - size, (h - size) / 2)
        nextButton:SetPos(w / 2 + textHalf, (h - size) / 2)
    end
    footer.Paint = function(this, w, h)
        K.Box(0, 0, w, 1, c.line)
        local page, count = getState()
        K.Text("PAGE " .. page .. " / " .. count, "ZC_K_Mid", w / 2, h / 2, c.text or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        if leftText then
            local txt = leftText()
            if txt then K.Text(txt, "ZC_K_Kicker", U(2), h / 2, c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
        end
    end
end

local function BuildAppearancePage(page, menu)
    local K = hg.UIKit
    if not K then
        ErrorNoHalt("[Static] appearance page: the UI kit is not loaded (cl_menu_0kit.lua)\n")
        return
    end
    local U, c = K.U, K.c

    local W, H = page:GetWide(), page:GetTall()
    local regionW = U(560) -- the left part of the screen is the character, the plate with the pages starts here
    local plateEdge = function(y) return regionW + SLOPE * y end

    page.Paint = function(this, w, h)
        -- the plate (leans the same way as the esc menu bars), its light edge, a soft light behind the cards
        surface.SetDrawColor(11, 11, 12, 246)
        K.Poly({{x = regionW, y = 0}, {x = w, y = 0}, {x = w, y = h}, {x = plateEdge(h), y = h}})
        surface.SetMaterial(gradDown)
        surface.SetDrawColor(26, 26, 28, 110)
        -- in strips that start at the leaning edge (a plain rectangle also tinted the triangle left of the edge)
        for y = 0, h - 1, 8 do
            local x = math.floor(plateEdge(y))
            local sh = math.min(8, h - y)
            surface.DrawTexturedRectUV(x, y, w - x, sh, 0, y / h, 1, (y + sh) / h)
        end
        surface.SetDrawColor(255, 74, 43, 255)
        K.Poly({{x = regionW, y = 0}, {x = regionW + U(4), y = 0}, {x = plateEdge(h) + U(4), y = h}, {x = plateEdge(h), y = h}})
    end

    local contentX = math.floor(plateEdge(H)) + U(44)
    local root = vgui.Create("DPanel", page)
    root:SetPos(contentX, U(34))
    root:SetSize(W - contentX - U(70), H - U(68))
    root.Paint = function() end

    local ui = {menu = menu, root = root, page = page}
    ui.AppearanceTable = table.Copy(hg.Appearance.LoadAppearanceFile(hg.Appearance.SelectedAppearance:GetString()) or APmodule.GetRandomAppearance())
    ui.AppearanceTable.AAttachments = ui.AppearanceTable.AAttachments or {"none", "none", "none", "none", "none", "none"}
    ui.AppearanceTable.AClothes = ui.AppearanceTable.AClothes or {}
    ui.AppearanceTable.ABodygroups = ui.AppearanceTable.ABodygroups or {}
    ui.AppearanceTable.AColor = ui.AppearanceTable.AColor or color_white
    ui.PreviewYaw = 0
    ui.Tab = nil
    ui.Sub = 1
    ui.Page = 1
    ui.Items = {}
    ui.Cards = {}

    local nameEntry, tabsRow, subsRow, countLabel, gridArea, footer
    local savedSnapshot
    local Sync, ShowPage, SelectTab, RefreshTab
    local OpenPresetBrowser, TryExit, OpenColourPicker, OpenBodygroupPicker, OpenTuner, ToggleShowcase

    local function modelData()
        local at = ui.AppearanceTable
        return APmodule.PlayerModels[1][at.AModel] or APmodule.PlayerModels[2][at.AModel]
    end

    local function ClothesValue(key)
        return ui.AppearanceTable.AClothes and ui.AppearanceTable.AClothes[key] or "normal"
    end

    local function AttachmentValue(id)
        local value = ui.AppearanceTable.AAttachments and ui.AppearanceTable.AAttachments[id]
        return value and value ~= "" and value or "none"
    end

    -- -----------------------------------------------------------------------
    -- the shared character preview of the esc menu
    -- -----------------------------------------------------------------------
    function Sync()
        if not IsValid(menu) then return end
        local pm = menu.previewModel
        if not IsValid(pm) then return end

        if not ui.PreviewOriginal then
            local base = pm.AppearanceTable
            if not base and menu.GetPreviewAppearance then
                base = select(1, menu:GetPreviewAppearance())
            end
            ui.PreviewOriginal = table.Copy(base or ui.AppearanceTable)
        end

        pm.AppearanceTable = ui.AppearanceTable
        pm:SetVisible(true)
        pm:SetAlpha(255)
        pm.EntityAngleOverride = Angle(0, ui.PreviewYaw or 0, 0)
        pm.SequenceNameOverride = nil
        pm.SequencePlaybackRate = nil
        pm.ActiveSequenceName = nil

        local holder = menu.previewHolder
        if IsValid(holder) then
            if not ui.HolderOriginal then
                ui.HolderOriginal = {
                    x = holder.TargetX or holder:GetX(),
                    y = holder.TargetY or holder:GetY(),
                    w = holder:GetWide(),
                    h = holder:GetTall(),
                }
            end
            -- a big picture so no part of the character is cut off (the old one was only as big as the main screen's)
            if ui.HolderW and (holder:GetWide() ~= ui.HolderW or holder:GetTall() ~= ui.HolderH) then
                holder:SetSize(ui.HolderW, ui.HolderH)
            end
            holder.TargetX = ui.HolderX or holder.TargetX
            holder.TargetY = ui.HolderY or ui.HolderOriginal.y
            holder.AppearanceFollow = true
            holder:SetVisible(true)
            holder:SetAlpha(255)
            holder:MoveToFront()
            if IsValid(ui.rotate) then ui.rotate:MoveToFront() end
            if IsValid(ui.presets) then ui.presets:MoveToFront() end
            if IsValid(ui.prompt) then ui.prompt:MoveToFront() end
        end
    end

    -- called when the page closes (another bar clicked, Return, menu closed): the character goes back where it was
    function ui.Release(hideCharacter)
        if ui.Released then return end
        ui.Released = true

        local pm = IsValid(menu) and menu.previewModel
        if IsValid(pm) then
            pm.AppearanceTable = table.Copy(ui.PreviewOriginal or ui.AppearanceTable)
            pm.EntityAngleOverride = nil
            pm.SequenceNameOverride = nil
            pm.SequencePlaybackRate = nil
            pm.ActiveSequenceName = nil
            pm.CamPosOverride = nil
            pm.FOVOverride = nil
            pm.LookAngOverride = nil
        end

        local holder = IsValid(menu) and menu.previewHolder
        if IsValid(holder) and ui.HolderOriginal then
            holder.AppearanceFollow = false
            holder:SetSize(ui.HolderOriginal.w, ui.HolderOriginal.h)
            holder.TargetX = ui.HolderOriginal.x
            holder.TargetY = ui.HolderOriginal.y
            holder.DockHidden = hideCharacter and true or false
        end

        if IsValid(ui.rotate) then ui.rotate:Remove() end
        if IsValid(ui.mixer) then ui.mixer:Remove() end
        if IsValid(ui.presets) then ui.presets:Remove() end
        if IsValid(ui.prompt) then ui.prompt:Remove() end
        if IsValid(ui.colourPopup) then ui.colourPopup:Remove() end
        if IsValid(ui.colourCatcher) then ui.colourCatcher:Remove() end
        if IsValid(ui.bodyPopup) then ui.bodyPopup:Remove() end
        if IsValid(ui.bodyCatcher) then ui.bodyCatcher:Remove() end
        if IsValid(ui.tunePopup) then ui.tunePopup:Remove() end
        if IsValid(ui.tuneCatcher) then ui.tuneCatcher:Remove() end
        if IsValid(menu) then
            if menu.AppearanceUI == ui then menu.AppearanceUI = nil end
            if menu.UseDefaultMenuMusic then menu:UseDefaultMenuMusic() end
        end
    end

    -- -----------------------------------------------------------------------
    -- appearance data
    -- -----------------------------------------------------------------------
    local function UpdateAppearance(tbl)
        ui.AppearanceTable = table.Copy(tbl or ui.AppearanceTable or {})
        local at = ui.AppearanceTable
        at.AAttachments = hg.Appearance.NormalizeAttachments and hg.Appearance.NormalizeAttachments(at.AAttachments) or at.AAttachments or {"none", "none", "none", "none", "none", "none"}
        at.AClothes = at.AClothes or {}
        at.ABodygroups = at.ABodygroups or {}
        at.AColor = at.AColor or color_white
        local data = modelData()
        if data and data.mdl then
            local facemapKey = hg.Appearance.FacemapsModels and hg.Appearance.FacemapsModels[data.mdl]
            local facemapSet = facemapKey and hg.Appearance.FacemapsSlots[facemapKey]
            if facemapSet and not facemapSet[at.AFacemap] then
                at.AFacemap = "Default"
            end
        end
        if IsValid(nameEntry) and nameEntry:GetValue() ~= (at.AName or "") then
            nameEntry:SetText(at.AName or "")
        end
        Sync()
    end

    local function ApplyAppearance()
        hg.Appearance.CreateAppearanceFile(hg.Appearance.SelectedAppearance:GetString(), ui.AppearanceTable)
        net.Start("OnlyGet_Appearance")
            net.WriteTable(ui.AppearanceTable)
        net.SendToServer()
        ui.PreviewOriginal = table.Copy(ui.AppearanceTable)
        savedSnapshot = BuildComparableAppearanceTable(ui.AppearanceTable)
        surface.PlaySound(SOUND_APPEARANCE_SUCCESS)
    end

    local function HasUnsavedChanges()
        return not AppearanceValueEqual(savedSnapshot or {}, BuildComparableAppearanceTable(ui.AppearanceTable))
    end

    local function SetColour(col)
        ui.AppearanceTable.AColor = Color(col.r, col.g, col.b)
        Sync()
    end

    local function SaveCurrentPreset()
        Derma_StringRequest("Save Preset", "Preset name", ui.AppearanceTable.AName or "", function(presetName)
            if not isstring(presetName) then return end
            presetName = string.Trim(presetName)
            if presetName == "" or #presetName < 2 then
                surface.PlaySound("buttons/button10.wav")
                notification.AddLegacy("Enter a preset name (min 2 chars)", NOTIFY_ERROR, 3)
                return
            end
            presetName = string.gsub(presetName, "[^%w%s_-]", "")
            SavePreset(presetName, ui.AppearanceTable)
            surface.PlaySound("buttons/button14.wav")
            notification.AddLegacy("Preset '" .. presetName .. "' saved!", NOTIFY_GENERIC, 3)
        end)
    end

    -- -----------------------------------------------------------------------
    -- cards
    -- -----------------------------------------------------------------------
    -- Dresses a preview entity the way the real player would look with one setting swapped.
    local function ApplyCardLook(view, ent, data, ov, atOverride)
        ov = ov or {}
        local at = atOverride or ui.AppearanceTable or {}
        local sexID = data.sex and 2 or 1
        local list = hg.Appearance.Clothes[sexID] or {}

        view.Mats = view.Mats or ent:GetMaterials()
        if not view.BodyGroups and hg.Appearance.RegisterEntityBodygroups then hg.Appearance.RegisterEntityBodygroups(ent, data.sex) end
        view.BodyGroups = view.BodyGroups or ent:GetBodyGroups()
        local mats = view.Mats

        ent:SetSubMaterial()
        for k, matName in pairs(data.submatSlots or {}) do
            local slot = 1
            for i = 1, #mats do
                if mats[i] == matName then
                    slot = i - 1
                    break
                end
            end
            local val = (ov.clothesMap and ov.clothesMap[k]) or ((ov.clothesKey == k) and ov.clothesVal) or (at.AClothes and at.AClothes[k])
            ent:SetSubMaterial(slot, list[val] or list.normal)
        end

        local face = ov.facemap or at.AFacemap
        local facemapSlot = hg.Appearance.FacemapsModels and hg.Appearance.FacemapsModels[data.mdl]
        if facemapSlot then
            for i = 1, #mats do
                local fm = hg.Appearance.FacemapsSlots[mats[i]]
                if fm and fm[face] then
                    ent:SetSubMaterial(i - 1, fm[face])
                end
            end
        end

        local bgTable = hg.Appearance.Bodygroups or {}
        local current = at.ABodygroups or {}
        for _, bg in ipairs(view.BodyGroups) do
            local val = (ov.bodygroupName == bg.name) and ov.bodygroupVal or current[bg.name]
            local entry = val and bgTable[bg.name] and bgTable[bg.name][sexID] and bgTable[bg.name][sexID][val]
            if entry then
                for i = 0, #bg.submodels do
                    if entry[1] == bg.submodels[i] then
                        ent:SetBodygroup(bg.id, i)
                        break
                    end
                end
            end
        end

        local col = at.AColor or color_white
        view.PlayerVec = view.PlayerVec or Vector(1, 1, 1)
        view.PlayerVec:SetUnpacked((col.r or 255) / 255, (col.g or 255) / 255, (col.b or 255) / 255)
        ent:SetNWVector("PlayerColor", view.PlayerVec)
    end

    local LABEL_H = U(64)

    -- opts: title, subtitle, tooltip, isActive(), onClick(), model, camera (CARD_VIEWS entry),
    --       modelData + overrides (dress a player model), accessory (accessory data), isNone, icon, glove
    local function AddCard(parent, opts)
        local card = vgui.Create("DButton", parent)
        card:SetText("")
        card:SetCursor("hand")
        if opts.tooltip and opts.tooltip ~= "" then
            card:SetTooltip(opts.tooltip)
        end
        card.HoverLerp = 0
        card.ActiveLerp = 0
        card.Spin = 0

        function card:DoClick()
            if opts.onClick then opts.onClick() end
        end

        function card:OnCursorEntered()
            surface.PlaySound("ui/rem_hover.wav")
        end

        local view
        if opts.model then
            view = vgui.Create("DModelPanel", card)
            view:SetMouseInputEnabled(false)
            view:SetModel(opts.model)
            view:SetAmbientLight(Color(120, 120, 124))

            local cam = opts.camera
            if cam then
                view:SetFOV(cam.fov)
                view:SetCamPos(Vector(cam.dist, 0, cam.z))
                view:SetLookAt(Vector(0, 0, cam.z))
            else
                view:SetFOV(40) -- accessories are framed from their own bounds in LayoutEntity
            end

            function view:PreDrawModel(ent)
                local acc = opts.accessory
                if acc and acc.bSetColor then
                    local ply = LocalPlayer()
                    local col = acc.vecColorOveride or (ply.GetPlayerColor and ply:GetPlayerColor() or ply:GetNWVector("PlayerColor", Vector(1, 1, 1)))
                    render.SetColorModulation(col[1], col[2], col[3])
                end
                return true -- DModelPanel skips drawing the model unless this returns true
            end

            function view:PostDrawModel(ent)
                if opts.accessory and opts.accessory.bSetColor then
                    render.SetColorModulation(1, 1, 1)
                end
            end

            function view:LayoutEntity(ent)
                if not self.Prepared then
                    self.Prepared = true
                    if opts.modelData then
                        for _, name in ipairs({"idle_suitcase", "idle_all_01", "reference"}) do
                            local seq = ent:LookupSequence(name)
                            if seq and seq >= 0 then
                                ent:SetSequence(seq)
                                break
                            end
                        end
                        ent.GetPlayerColor = function()
                            return view.PlayerVec or Vector(1, 1, 1)
                        end
                    end
                end

                ent:SetAngles(opts.accessory and angle_zero or Angle(0, (opts.baseYaw or 0) + card.Spin, 0))

                if opts.modelData then
                    ent:SetCycle(0)
                    ApplyCardLook(self, ent, opts.modelData, opts.overrides)
                elseif opts.accessory then
                    local acc = opts.accessory
                    local skin = acc.skin
                    if isfunction(skin) then
                        local ok, value = pcall(skin, LocalPlayer())
                        skin = ok and value or 0
                    end
                    ent:SetSkin(skin or 0)
                    ent:SetBodyGroups(acc.bodygroups or "")
                    if acc.SubMat then
                        ent:SetSubMaterial(0, acc.SubMat)
                    end

                    -- frame the whole model from its own bounds and orbit around it
                    if not self.AccessoryFrame then
                        local mn, mx = ent:GetRenderBounds()
                        self.AccessoryFrame = {center = (mn + mx) * 0.5, dist = math.max(mn:Distance(mx), 4) * 1.05}
                    end
                    local frame = self.AccessoryFrame
                    local yaw = math.rad(card.Spin)
                    self:SetLookAt(frame.center)
                    self:SetCamPos(frame.center + Vector(math.cos(yaw) * frame.dist, math.sin(yaw) * frame.dist, frame.dist * 0.3))
                end
            end
        end

        card.PerformLayout = function(self, w, h)
            if IsValid(view) then
                view:SetPos(0, 0)
                view:SetSize(w, math.max(h - LABEL_H, 1))
            end
        end

        function card:Think()
            self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, self:IsHovered() and 1 or 0)
            self.IsActive = opts.isActive and opts.isActive() or false
            self.ActiveLerp = LerpFT(0.2, self.ActiveLerp or 0, self.IsActive and 1 or 0)
            -- hovering a CS:GO glove tries it on the character in the preview
            if opts.glove and self:IsHovered() then
                hg.StaticGlovePreview = opts.glove
                hg.StaticGlovePreviewCard = self
            end
            self.Spin = self.Spin + RealFrameTime() * (opts.accessory and 28 or 40) * (opts.accessory and 1 or self.HoverLerp)
        end

        function card:Paint(w, h)
            local hl, al = self.HoverLerp or 0, self.ActiveLerp or 0
            local viewH = h - LABEL_H

            -- picture area: dark with a soft light behind the item
            surface.SetDrawColor(14, 14, 15, 255)
            surface.DrawRect(0, 0, w, viewH)
            surface.SetMaterial(gradDown)
            surface.SetDrawColor(66, 60, 56, 70 + 60 * hl)
            surface.DrawTexturedRect(0, 0, w, viewH)

            if opts.icon then
                local size = math.min(w, viewH) - S(24)
                surface.SetDrawColor(255, 255, 255, 255)
                surface.SetMaterial(opts.icon)
                surface.DrawTexturedRect((w - size) / 2, (viewH - size) / 2, size, size)
            end

            if opts.isNone then
                local cx, cy, r = w / 2, viewH / 2, math.min(w, viewH) * 0.24
                surface.SetDrawColor(150, 148, 144, 255)
                local steps = 28
                for i = 0, steps - 1, 2 do
                    local a1, a2 = (i / steps) * math.pi * 2, ((i + 1) / steps) * math.pi * 2
                    surface.DrawLine(cx + math.cos(a1) * r, cy + math.sin(a1) * r, cx + math.cos(a2) * r, cy + math.sin(a2) * r)
                end
                local d = r * 0.5
                surface.DrawLine(cx - d, cy - d, cx + d, cy + d)
                surface.DrawLine(cx + d, cy - d, cx - d, cy + d)
            end

            -- label band
            local v = Lerp(math.max(al, hl * 0.5), 32, 46)
            surface.SetDrawColor(v, v, v + 2, 255)
            surface.DrawRect(0, viewH, w, LABEL_H)
            K.Text(K.Fit(opts.title or "", "ZC_AP2_Card", w - U(24)), "ZC_AP2_Card", U(12), viewH + U(22), c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if opts.subtitle and opts.subtitle ~= "" then
                K.Text(K.Fit(string.upper(opts.subtitle), "ZC_AP2_Cap", w - U(24)), "ZC_AP2_Cap", U(12), viewH + U(46), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        end

        function card:PaintOver(w, h)
            local a = self.ActiveLerp or 0
            if a > 0.01 then
                surface.SetDrawColor(255, 74, 43, 255 * a)
                local t = U(2)
                surface.DrawRect(0, 0, w, t)
                surface.DrawRect(0, h - t, w, t)
                surface.DrawRect(0, 0, t, h)
                surface.DrawRect(w - t, 0, t, h)
                surface.SetFont("ZC_AP2_Cap")
                local tw = surface.GetTextSize("EQUIPPED")
                local tagW, tagH = tw + U(18), U(18)
                surface.DrawRect(w - tagW - t, t, tagW, tagH)
                K.Text("EQUIPPED", "ZC_AP2_Cap", w - tagW / 2 - t, t + tagH / 2, Color(11, 11, 12, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            elseif (self.HoverLerp or 0) > 0.01 then
                surface.SetDrawColor(255, 74, 43, 150 * self.HoverLerp)
                surface.DrawOutlinedRect(0, 0, w, h, 1)
            end
        end

        return card
    end

    -- -----------------------------------------------------------------------
    -- what each tab shows (every builder returns a list of card options)
    -- -----------------------------------------------------------------------
    local function ItemsModel()
        local models = {}
        for k, v in pairs(APmodule.PlayerModels[1] or {}) do models[k] = v end
        for k, v in pairs(APmodule.PlayerModels[2] or {}) do models[k] = v end
        local items = {}
        for k, v in SortedPairs(models) do
            local legacy = string.find(string.lower(tostring(k) .. " " .. tostring(v.name or "")), "legacy", 1, true)
            if not legacy then
                items[#items + 1] = {
                    title = k,
                    subtitle = v.sex and "Female model" or "Male model",
                    model = v.mdl,
                    camera = CARD_VIEWS.body,
                    modelData = v,
                    overrides = {},
                    isActive = function() return ui.AppearanceTable.AModel == k end,
                    onClick = function()
                        ui.AppearanceTable.AModel = k
                        UpdateAppearance(ui.AppearanceTable)
                        surface.PlaySound("player/weapon_draw_0" .. math.random(2, 5) .. ".wav")
                    end,
                }
            end
        end
        return items
    end

    local function ItemsClothes(key)
        local data = modelData()
        local items = {}
        if not data then return items end
        local camera = key == "main" and CARD_VIEWS.torso or (key == "pants" and CARD_VIEWS.legs or CARD_VIEWS.boots)
        for k, _ in SortedPairs(hg.Appearance.Clothes[data.sex and 2 or 1] or {}) do
            local tip = hg.Appearance.ClothesDesc[k] and hg.Appearance.ClothesDesc[k].desc or nil
            items[#items + 1] = {
                title = string.NiceName(k),
                subtitle = FirstLine(tip) or "Clothing",
                tooltip = tip,
                model = data.mdl,
                camera = camera,
                modelData = data,
                overrides = {clothesKey = key, clothesVal = k},
                isActive = function() return ClothesValue(key) == k end,
                onClick = function()
                    ui.AppearanceTable.AClothes[key] = k
                    Sync()
                    surface.PlaySound("player/weapon_draw_0" .. math.random(2, 5) .. ".wav")
                end,
            }
        end
        return items
    end

    -- CS:GO gloves are whatever has "CS:GO" / "CSGO" / "CS GO" in its name (they come from the Clothing+ addon)
    local function IsCsgoGlove(name)
        return CsgoVariant(name) ~= nil or string.find(string.lower(tostring(name)), "cs[%s:_%-%.]*go") ~= nil
    end

    local function ItemsGloves(sub)
        local data = modelData()
        local items = {}
        if not data then return items end
        local csgoOnly = sub == 2
        local gloves = hg.Appearance.Bodygroups["HANDS"] and hg.Appearance.Bodygroups["HANDS"][data.sex and 2 or 1] or {}

        for k, v in SortedPairs(gloves) do
            local skip = IsCsgoGlove(k) ~= csgoOnly
            -- locked behind the shop only when the entry actually names a shop item
            if not skip and v["ID"] and v[2] and not LocalPlayer():PS_HasItem(v["ID"]) and not hg.Appearance.GetAccessToAll(LocalPlayer()) then skip = true end
            local variant = csgoOnly and CsgoVariant(k) or nil
            if not skip and variant and ZCGloves.HasModel and not ZCGloves.HasModel(variant.model) then skip = true end -- glove files not installed
            if not skip then
                items[#items + 1] = {
                    title = variant and string.gsub(variant.name, "^CS:GO ", "") or (csgoOnly and tostring(k) or string.NiceName(k)),
                    subtitle = variant and variant.label or (csgoOnly and "CS:GO" or "Gloves"),
                    icon = variant and GloveIcon(variant) or nil,
                    glove = variant,
                    model = (not variant) and data.mdl or nil,
                    camera = CARD_VIEWS.hands,
                    modelData = (not variant) and data or nil,
                    overrides = {bodygroupName = "HANDS", bodygroupVal = k},
                    isActive = function() return (ui.AppearanceTable.ABodygroups and ui.AppearanceTable.ABodygroups["HANDS"]) == k end,
                    onClick = function()
                        ui.AppearanceTable.ABodygroups = ui.AppearanceTable.ABodygroups or {}
                        ui.AppearanceTable.ABodygroups["HANDS"] = k
                        Sync()
                        surface.PlaySound("player/weapon_draw_0" .. math.random(2, 5) .. ".wav")
                    end,
                }
            end
        end
        return items
    end

    local function FacemapSet()
        local data = modelData()
        if not data then return nil end
        local facemapKey = hg.Appearance.FacemapsModels and hg.Appearance.FacemapsModels[data.mdl]
        return facemapKey and hg.Appearance.FacemapsSlots[facemapKey] or nil
    end

    local function ItemsFacemap()
        local data, set = modelData(), FacemapSet()
        local items = {}
        if not data or not set then return items end
        for k, _ in SortedPairs(set) do
            items[#items + 1] = {
                title = k,
                subtitle = "Face",
                model = data.mdl,
                camera = CARD_VIEWS.face,
                modelData = data,
                overrides = {facemap = k},
                isActive = function() return (ui.AppearanceTable.AFacemap or "Default") == k end,
                onClick = function()
                    ui.AppearanceTable.AFacemap = k
                    Sync()
                    surface.PlaySound("player/weapon_draw_0" .. math.random(2, 5) .. ".wav")
                end,
            }
        end
        return items
    end

    local function ItemsAccessory(slotID, placements, title)
        local items = {{
            title = "None",
            subtitle = "Empty slot",
            isNone = true,
            isActive = function() return AttachmentValue(slotID) == "none" end,
            onClick = function()
                ui.AppearanceTable.AAttachments[slotID] = "none"
                Sync()
                surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav")
            end,
        }}

        for k, v in SortedPairs(hg.Accessories or {}) do
            local skip = not placements[v.placement] or not (v.model or v.femmodel)
            if not skip and not LocalPlayer():PS_HasItem(k) and v.bPointShop and not hg.Appearance.GetAccessToAll(LocalPlayer()) then skip = true end
            if not skip then
                items[#items + 1] = {
                    title = string.NiceName(v.name or k),
                    subtitle = v.placement or title,
                    model = v.model or v.femmodel,
                    accessory = v,
                    isActive = function() return AttachmentValue(slotID) == k end,
                    onClick = function()
                        -- the same item can't be worn in both slots: picking it moves it here
                        for other = 1, ATTACHMENT_SLOTS do
                            if other ~= slotID and ui.AppearanceTable.AAttachments[other] == k then
                                ui.AppearanceTable.AAttachments[other] = "none"
                            end
                        end
                        ui.AppearanceTable.AAttachments[slotID] = k
                        Sync()
                        surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav")
                    end,
                }
            end
        end
        return items
    end

    -- showcase: matching outfits. The jacket and the pants share a name, one click puts on both
    local function ItemsShowcase()
        local data = modelData()
        local items = {}
        if not data then return items end
        for k in SortedPairs(hg.Appearance.Clothes[data.sex and 2 or 1] or {}) do
            local tip = hg.Appearance.ClothesDesc[k] and hg.Appearance.ClothesDesc[k].desc or nil
            items[#items + 1] = {
                title = string.NiceName(k),
                subtitle = "Jacket + Pants",
                tooltip = tip,
                model = data.mdl,
                camera = CARD_VIEWS.body,
                modelData = data,
                overrides = {clothesMap = {main = k, pants = k}},
                isActive = function() return ClothesValue("main") == k and ClothesValue("pants") == k end,
                onClick = function()
                    ui.AppearanceTable.AClothes.main = k
                    ui.AppearanceTable.AClothes.pants = k
                    Sync()
                    surface.PlaySound("player/weapon_draw_0" .. math.random(2, 5) .. ".wav")
                end,
            }
        end
        return items
    end

    local HAT, FACE, BODY = {head = true, ears = true}, {face = true}, {torso = true, spine = true}

    -- subs() returns the names of the small tabs under the main tab (nil = none); items(sub) the cards
    local TABS = {
        {key = "model", label = "Model", view = "full",
            subs = function()
                if FacemapSet() then return {"Model", "Facemap"} end
                return nil
            end,
            items = function(sub)
                if sub == 2 then return ItemsFacemap() end
                return ItemsModel()
            end},
        {key = "jacket", label = "Jacket", view = "full", items = function() return ItemsClothes("main") end},
        {key = "pants", label = "Pants", view = "full", items = function() return ItemsClothes("pants") end},
        {key = "boots", label = "Boots", view = "full", items = function() return ItemsClothes("boots") end},
        {key = "hat", label = "Hat", view = "full", slots = 2,
            subs = function() return {"Hat 1", "Hat 2"} end,
            items = function(sub) return ItemsAccessory(sub == 2 and 4 or 1, HAT, "Hat") end},
        {key = "face", label = "Face", view = "full", slots = 2,
            subs = function() return {"Face 1", "Face 2"} end,
            items = function(sub) return ItemsAccessory(sub == 2 and 5 or 2, FACE, "Face") end},
        {key = "showcase", label = "Showcase", view = "full", hidden = true, items = function() return ItemsShowcase() end},
        {key = "body", label = "Body", view = "full", slots = 2,
            subs = function() return {"Body 1", "Body 2"} end,
            items = function(sub) return ItemsAccessory(sub == 2 and 6 or 3, BODY, "Body") end},
        {key = "gloves", label = "Gloves", view = "full",
            subs = function() return {"Default", "CS:GO"} end,
            items = function(sub) return ItemsGloves(sub) end},
    }

    local function TabByKey(key)
        for _, tab in ipairs(TABS) do
            if tab.key == key then return tab end
        end
    end

    -- -----------------------------------------------------------------------
    -- layout: header, name, tabs, small tabs, cards, footer
    -- -----------------------------------------------------------------------
    local header = K.Header(root, "Appearance", "Customize")

    header:AddButton("Showcase", function() ToggleShowcase() end)
    header:AddButton("Presets", function() OpenPresetBrowser() end)
    local colourButton, bodyButton
    colourButton = header:AddButton("Colour", function() OpenColourPicker(colourButton) end)
    bodyButton = header:AddButton("Bodygroups", function() OpenBodygroupPicker(bodyButton) end)
    local tuneButton
    tuneButton = header:AddButton("Tune", function() OpenTuner(tuneButton) end)
    header:AddButton("Random", function()
        local random = APmodule.GetRandomAppearance()
        if random then
            random.AName = ui.AppearanceTable.AName
            UpdateAppearance(random)
            RefreshTab()
            surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav")
        end
    end)
    local saveButton = header:AddButton("Save", function() ApplyAppearance() end, true)

    -- name + unsaved marker
    local nameRow = vgui.Create("DPanel", root)
    nameRow:Dock(TOP)
    nameRow:SetTall(U(48))
    nameRow:DockMargin(0, U(8), 0, 0)
    nameRow.Paint = function(this, w, h)
        K.Text("NAME", "ZC_K_Kicker", U(2), h / 2, c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        -- (comparing the whole look is not free: only a few times a second)
        if CurTime() > (ui.NextUnsavedCheck or 0) then
            ui.NextUnsavedCheck = CurTime() + 0.25
            ui.Unsaved = HasUnsavedChanges()
        end
        if ui.Unsaved then
            local pulse = 150 + 105 * (0.5 + 0.5 * math.sin(CurTime() * 4))
            surface.SetDrawColor(255, 74, 43, pulse)
            surface.DrawRect(w - U(168), h / 2 - U(3), U(6), U(6))
            K.Text("UNSAVED CHANGES", "ZC_K_Kicker", w - U(156), h / 2, c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    nameEntry = vgui.Create("DTextEntry", nameRow)
    nameEntry:SetPos(U(56), U(8))
    nameEntry:SetSize(U(320), U(32))
    nameEntry:SetText(ui.AppearanceTable.AName or "")
    nameEntry:SetUpdateOnType(true)
    K.SkinEntry(nameEntry, "Character name")
    function nameEntry:OnValueChange(val)
        ui.AppearanceTable.AName = val
        Sync()
    end

    -- the big title of the showcase page (only shown there)
    local showcaseTitle = vgui.Create("DPanel", root)
    showcaseTitle:Dock(TOP)
    showcaseTitle:SetTall(U(104))
    showcaseTitle:DockMargin(0, U(4), 0, 0)
    showcaseTitle:SetVisible(false)
    showcaseTitle.Paint = function(this, w, h)
        K.Text("SHOWCASE", "ZC_AP2_Showcase", U(2), h / 2 - U(6), color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        surface.SetDrawColor(255, 74, 43, 255)
        surface.DrawRect(U(4), h - U(10), U(120), U(4))
        K.Text(ui.CountText or "", "ZC_K_Kicker", w - U(2), h - U(16), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    ui.showcaseTitle = showcaseTitle

    -- main tabs
    tabsRow = vgui.Create("DPanel", root)
    tabsRow:Dock(TOP)
    tabsRow:SetTall(U(44))
    tabsRow:DockMargin(0, U(4), 0, 0)
    tabsRow.Paint = function() end
    tabsRow.PerformLayout = function(this, w, h)
        local gap = U(6)
        local children = this:GetChildren()
        local n = math.max(#children, 1)
        local tabW = math.floor((w - gap * (n - 1)) / n)
        for index, child in ipairs(children) do
            child:SetSize(tabW, h)
            child:SetPos((index - 1) * (tabW + gap), 0)
        end
    end

    for _, tab in ipairs(TABS) do
      if not tab.hidden then
        local btn = vgui.Create("DButton", tabsRow)
        btn:SetText("")
        btn:SetCursor("hand")
        btn.Hover = 0
        btn.Active = 0
        btn.Think = function(this)
            this.Hover = LerpFT(0.25, this.Hover or 0, this:IsHovered() and 1 or 0)
            this.Active = LerpFT(0.2, this.Active or 0, ui.Tab == tab.key and 1 or 0)
        end
        btn.OnCursorEntered = function() surface.PlaySound("ui/rem_hover.wav") end
        btn.DoClick = function()
            if ui.Tab == tab.key then return end
            surface.PlaySound("ui/rem_select.wav")
            SelectTab(tab.key, 1)
        end
        btn.Paint = function(this, w, h)
            local hl = math.max(this.Hover or 0, this.Active or 0)
            local slant = U(7)
            local v = Lerp(hl, 24, 50)
            surface.SetDrawColor(v, v, v + 2, 240)
            K.Slanted(0, 0, w, h, slant)
            if (this.Active or 0) > 0.01 then
                surface.SetDrawColor(255, 74, 43, 255 * this.Active)
                surface.DrawRect(0, h - U(3), w - slant, U(3))
            end
            local t = Lerp(hl, 170, 255)
            K.Text(string.upper(tab.label), "ZC_AP2_Tab", w / 2 - slant / 2, h / 2 - U(1), Color(t, t, t), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return true
        end
      end
    end

    -- small tabs (Hat 1 | Hat 2 ...) and the counter on the right
    subsRow = vgui.Create("DPanel", root)
    subsRow:Dock(TOP)
    subsRow:SetTall(U(46))
    subsRow:DockMargin(0, U(8), 0, 0)
    subsRow.Paint = function(this, w, h)
        K.Text(ui.CountText or "", "ZC_K_Kicker", w - U(2), h / 2, c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local function RebuildSubs(names)
        subsRow:Clear()
        local x = 0
        for index, name in ipairs(names or {}) do
            local btn = vgui.Create("DButton", subsRow)
            btn:SetText("")
            btn:SetCursor("hand")
            btn.Hover = 0
            surface.SetFont("ZC_AP2_Sub")
            local tw = surface.GetTextSize(string.upper(name))
            btn:SetPos(x, U(6))
            btn:SetSize(tw + U(44), U(34))
            x = x + btn:GetWide() + U(4)
            btn.Think = function(this) this.Hover = LerpFT(0.25, this.Hover or 0, this:IsHovered() and 1 or 0) end
            btn.DoClick = function()
                if ui.Sub == index then return end
                surface.PlaySound("ui/rem_select.wav")
                SelectTab(ui.Tab, index)
            end
            btn.Paint = function(this, w, h)
                local slant = U(6)
                local selected = ui.Sub == index
                if selected then
                    surface.SetDrawColor(255, 74, 43, 255)
                else
                    local v = Lerp(this.Hover, 26, 46)
                    surface.SetDrawColor(v, v, v + 2, 240)
                end
                K.Slanted(0, 0, w, h, slant)
                K.Text(string.upper(name), "ZC_AP2_Sub", w / 2 - slant / 2, h / 2, selected and c.ink or c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                return true
            end
        end
    end

    -- footer: the pages
    footer = vgui.Create("DPanel", root)
    footer:Dock(BOTTOM)
    footer:SetTall(U(PAGER_H))
    footer:DockMargin(0, U(8), 0, 0)

    local function ColourEquals(a, b)
        return a and b and a.r == b.r and a.g == b.g and a.b == b.b
    end

    -- the colour picker: opens under the Colour button (swatches, and a mixer for anything else)
    function OpenColourPicker(anchor)
        if IsValid(ui.colourPopup) then
            ui.colourPopup:Remove()
            if IsValid(ui.colourCatcher) then ui.colourCatcher:Remove() end
            return
        end

        local catcher = vgui.Create("DButton", menu)
        ui.colourCatcher = catcher
        catcher:SetText("")
        catcher:SetSize(ScrW(), ScrH())
        catcher:SetPos(0, 0)
        catcher.Paint = function() end
        catcher.DoClick = function()
            if IsValid(ui.colourPopup) then ui.colourPopup:Remove() end
            catcher:Remove()
        end
        catcher:MoveToFront()

        local pw, ph = U(344), U(420)
        local ax, ay = anchor:LocalToScreen(0, anchor:GetTall() + U(8))
        local pop = vgui.Create("DPanel", menu)
        ui.colourPopup = pop
        pop:SetSize(pw, ph)
        pop:SetPos(math.Clamp(ax + anchor:GetWide() - pw, U(10), ScrW() - pw - U(10)), math.min(ay, ScrH() - ph - U(10)))
        pop:MoveToFront()
        pop.Paint = function(this, w, h)
            surface.SetDrawColor(11, 11, 12, 252)
            surface.DrawRect(0, 0, w, h)
            K.Outline(0, 0, w, h, Color(255, 255, 255, 70))
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, w, U(3))
            K.Text("COLOUR", "ZC_K_Kicker", U(18), U(26), c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        pop.OnRemove = function()
            if IsValid(catcher) then catcher:Remove() end
        end

        local cols = 6
        local size, gap = U(40), U(8)
        for index, col in ipairs(PLAYER_COLOURS) do
            local sw = vgui.Create("DButton", pop)
            sw:SetText("")
            sw:SetCursor("hand")
            sw:SetSize(size, size)
            sw:SetPos(U(18) + ((index - 1) % cols) * (size + gap), U(48) + math.floor((index - 1) / cols) * (size + gap))
            sw.Paint = function(this, w, h)
                surface.SetDrawColor(col.r, col.g, col.b, 255)
                surface.DrawRect(0, 0, w, h)
                if ColourEquals(ui.AppearanceTable.AColor, col) then
                    surface.SetDrawColor(255, 255, 255, 255)
                    surface.DrawOutlinedRect(-U(3), -U(3), w + U(6), h + U(6), U(2))
                elseif this:IsHovered() then
                    surface.SetDrawColor(255, 255, 255, 120)
                    surface.DrawOutlinedRect(0, 0, w, h, 1)
                end
                return true
            end
            sw.DoClick = function()
                surface.PlaySound("ui/rem_click.wav")
                SetColour(col)
            end
        end

        local mixer = vgui.Create("DColorMixer", pop)
        mixer:SetPos(U(18), U(48) + 2 * (size + gap) + U(10))
        mixer:SetSize(pw - U(36), ph - (U(48) + 2 * (size + gap) + U(10)) - U(18))
        mixer:SetPalette(false)
        mixer:SetAlphaBar(false)
        mixer:SetWangs(true)
        mixer:SetColor(ui.AppearanceTable.AColor or color_white)
        function mixer:ValueChanged(col) SetColour(col) end
    end

    -- the bodygroup picker: every bodygroup this character can use, with one option to step through
    function OpenBodygroupPicker(anchor)
        if IsValid(ui.bodyPopup) then
            ui.bodyPopup:Remove()
            return
        end
        if IsValid(ui.colourPopup) then ui.colourPopup:Remove() end

        -- pants / sheet (= jacket) / shoes, read off the previewed model and off your own player model.
        -- (when none of those three exist on either, everything else the model has is listed so there is still something to pick)
        local data = modelData()
        local sources = {}
        local previewEnt = IsValid(menu.previewModel) and menu.previewModel:GetEntity() or nil
        if IsValid(previewEnt) then sources[#sources + 1] = previewEnt end
        if IsValid(LocalPlayer()) then sources[#sources + 1] = LocalPlayer() end

        -- every bodygroup the model has that offers a choice, in the model's own order and under its own names
        -- (read off the previewed model and your player model)
        local groups, seen = {}, {}
        local sexIndex = data and data.sex and 2 or 1
        for _, ent in ipairs(sources) do
            if hg.Appearance.RegisterEntityBodygroups then hg.Appearance.RegisterEntityBodygroups(ent, data and data.sex) end
            for _, bg in ipairs(ent:GetBodyGroups()) do
                local lname = bg.name and string.lower(bg.name)
                -- not listed: the hands / gloves (own tab), bill, and the body mesh named after the model (male_09 ...)
                local hidden = lname and (lname == "hands" or lname == "gloves2" or lname == "bill" or string.find(lname, "^male_%d") or string.find(lname, "^female_%d"))
                if lname and not hidden and not seen[lname] then
                    seen[lname] = true
                    local group = {bg = bg.name, name = bg.name, options = {}, idx = {}, id = bg.id}
                    if lname == "hands" then
                        -- the gloves keep their own list (None, Gloves, ...), the same one the Gloves tab uses
                        group.bg = "HANDS"
                        local set = hg.Appearance.Bodygroups["HANDS"] and hg.Appearance.Bodygroups["HANDS"][sexIndex] or {}
                        for key, v in SortedPairs(set) do
                            local locked = istable(v) and v["ID"] and v[2] and not LocalPlayer():PS_HasItem(v["ID"]) and not hg.Appearance.GetAccessToAll(LocalPlayer())
                            if not locked then group.options[#group.options + 1] = key end
                        end
                    else
                        for i = 0, #bg.submodels do
                            local sub = bg.submodels[i]
                            if isstring(sub) and sub ~= "" then
                                group.options[#group.options + 1] = sub
                                group.idx[#group.options] = i
                            end
                        end
                    end
                    if #group.options > 0 then groups[#groups + 1] = group end
                end
            end
        end

        -- accessories: a section is added only when a worn accessory's model really has bodygroups to choose from
        -- (nothing is added - no empty section - for accessories without any)
        local accessoryRows = {}
        if hg.GetAccessoryBodygroups then
            local worn = {}
            for _, accessory in ipairs(istable(ui.AppearanceTable.AAttachments) and ui.AppearanceTable.AAttachments or {}) do
                if isstring(accessory) and accessory ~= "" and accessory ~= "none" and not worn[accessory] and hg.Accessories and hg.Accessories[accessory] then
                    worn[accessory] = true
                    for _, bg in ipairs(hg.GetAccessoryBodygroups(accessory)) do
                        accessoryRows[#accessoryRows + 1] = {
                            bg = hg.AccessoryBodygroupKey(accessory, bg.name),
                            name = string.NiceName(hg.Accessories[accessory].name or accessory) .. " - " .. bg.name,
                            options = bg.options,
                            idx = bg.idx,
                            accessory = true,
                        }
                    end
                    -- skins: only for accessories that ask for it (skinpick) and whose model really has more than one
                    local skins = hg.Accessories[accessory].skinpick and hg.GetAccessorySkinCount and hg.GetAccessorySkinCount(accessory) or 1
                    if skins > 1 then
                        local options, labels = {}, {}
                        for i = 0, math.min(skins, 64) - 1 do
                            options[#options + 1] = tostring(i)
                            labels[#labels + 1] = "Skin " .. (i + 1)
                        end
                        accessoryRows[#accessoryRows + 1] = {
                            bg = hg.AccessorySkinKey(accessory),
                            name = string.NiceName(hg.Accessories[accessory].name or accessory) .. " - Skin",
                            options = options,
                            labels = labels,
                            idx = {},
                            accessory = true,
                        }
                    end
                end
            end
        end
        if #accessoryRows > 0 then
            groups[#groups + 1] = {header = "ACCESSORIES"}
            for _, row in ipairs(accessoryRows) do groups[#groups + 1] = row end
        end

        local catcher = vgui.Create("DButton", menu)
        ui.bodyCatcher = catcher
        catcher:SetText("")
        catcher:SetSize(ScrW(), ScrH())
        catcher.Paint = function() end
        catcher.DoClick = function()
            if IsValid(ui.bodyPopup) then ui.bodyPopup:Remove() end
        end
        catcher:MoveToFront()

        local rowCount = math.max(#groups, 1)
        local rowH = math.min(U(58), math.floor((ScrH() - U(260)) / rowCount))
        local pw = U(460)
        local ph = U(60) + rowCount * rowH + U(16)
        local ax, ay = anchor:LocalToScreen(0, anchor:GetTall() + U(8))
        local pop = vgui.Create("DPanel", menu)
        ui.bodyPopup = pop
        pop:SetSize(pw, ph)
        pop:SetPos(math.Clamp(ax + anchor:GetWide() - pw, U(10), ScrW() - pw - U(10)), math.min(ay, ScrH() - ph - U(10)))
        pop:MoveToFront()
        pop.Paint = function(this, w, h)
            surface.SetDrawColor(11, 11, 12, 252)
            surface.DrawRect(0, 0, w, h)
            K.Outline(0, 0, w, h, Color(255, 255, 255, 70))
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, w, U(3))
            K.Text("BODYGROUPS", "ZC_K_Kicker", U(18), U(28), c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if #groups == 0 then
                K.Text("THIS MODEL HAS NO BODYGROUPS", "ZC_K_Kicker", U(18), U(80), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end

        end
        pop.OnRemove = function()
            if IsValid(catcher) then catcher:Remove() end
        end

        local number = 0
        for index, group in ipairs(groups) do
          if group.header then
            local hrow = vgui.Create("DPanel", pop)
            hrow:SetPos(U(12), U(52) + (index - 1) * rowH)
            hrow:SetSize(pw - U(24), rowH - U(8))
            hrow.Paint = function(this, w, h)
                K.Text(group.header, "ZC_K_Kicker", U(2), h / 2 + U(6), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                surface.SetDrawColor(255, 255, 255, 40)
                surface.DrawRect(0, h - 1, w, 1)
            end
          else
            number = number + 1
            local count = #group.options
            local function current()
                local value = ui.AppearanceTable.ABodygroups and ui.AppearanceTable.ABodygroups[group.bg or ""]
                for i, key in ipairs(group.options) do
                    if key == value then return i end
                end
                return 1 -- not chosen yet: the model's own first option
            end
            local function step(delta)
                if count == 0 then return end
                local i = ((current() - 1 + delta) % count) + 1
                ui.AppearanceTable.ABodygroups = ui.AppearanceTable.ABodygroups or {}
                ui.AppearanceTable.ABodygroups[group.bg] = group.options[i]
                -- straight onto the preview as well, then the usual way
                local pe = IsValid(menu.previewModel) and menu.previewModel:GetEntity() or nil
                if IsValid(pe) and group.idx[i] and group.id then pe:SetBodygroup(group.id, group.idx[i]) end
                Sync()
                print("[Static] bodygroup " .. tostring(group.bg) .. " -> " .. tostring(group.options[i]) .. " (index " .. tostring(group.idx[i]) .. ", preview now " .. tostring(IsValid(pe) and group.id and pe:GetBodygroup(group.id)) .. ")")
                surface.PlaySound("ui/rem_select.wav")
            end

            local row = vgui.Create("DPanel", pop)
            row:SetPos(U(12), U(52) + (index - 1) * rowH)
            row:SetSize(pw - U(24), rowH - U(8))
            row.Paint = function(this, w, h)
                surface.SetDrawColor(26, 26, 28, 235)
                surface.DrawRect(0, 0, w, h)
                K.Text(number .. ".  " .. K.Fit(group.name, "ZC_K_Kicker", U(130)), "ZC_K_Kicker", U(14), h / 2, c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                if count == 0 then
                    K.Text("NOT ON THIS MODEL", "ZC_K_Kicker", w - U(14), h / 2, c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    return
                end
                local i = current()
                K.Text(K.Fit(group.labels and group.labels[i] or group.options[i], "ZC_K_Small", U(130)), "ZC_K_Small", w - U(158), h / 2, c.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                -- the counter turns red when the preview is not showing what is picked (something reset it)
                local pe = IsValid(menu.previewModel) and menu.previewModel:GetEntity() or nil
                local chosen = ui.AppearanceTable.ABodygroups and ui.AppearanceTable.ABodygroups[group.bg]
                local mismatch = chosen and group.idx[i] and group.id and IsValid(pe) and pe:GetBodygroup(group.id) ~= group.idx[i]
                K.Text(string.format("%02d / %02d", i, count), "ZC_K_Kicker", w - U(94), h / 2, mismatch and Color(255, 74, 43) or c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            if count > 0 then
                for _, side in ipairs({-1, 1}) do
                    local b = vgui.Create("DButton", row)
                    b:SetText("")
                    b:SetCursor("hand")
                    b:SetSize(U(34), rowH - U(8))
                    b:SetPos(side == -1 and (pw - U(24) - U(150)) or (pw - U(24) - U(42)), 0)
                    b.Paint = function(this, w, h)
                        DrawTriangle(w / 2, h / 2, U(11), side == 1, Color(255, 255, 255, this:IsHovered() and 255 or 170))
                        return true
                    end
                    b.DoClick = function() step(side) end
                end
            end
          end
        end
    end


    -- -----------------------------------------------------------------------
    -- accessory tuner: moves / turns / resizes any worn accessory. Saved with the appearance (as a change on top of
    -- the accessory's own placement), shown live in the preview, and "Copy" gives the final values as a Lua line.
    -- -----------------------------------------------------------------------
    local TUNE_ROWS = {
        {label = "UP",      i = 1, steps = {0.1, 0.5, 2},  fmt = "%+.1f"},
        {label = "FORWARD", i = 2, steps = {0.1, 0.5, 2},  fmt = "%+.1f"},
        {label = "SIDE",    i = 3, steps = {0.1, 0.5, 2},  fmt = "%+.1f"},
        {label = "PITCH",   i = 4, steps = {1, 5, 15},     fmt = "%+.0f"},
        {label = "YAW",     i = 5, steps = {1, 5, 15},     fmt = "%+.0f"},
        {label = "ROLL",    i = 6, steps = {1, 5, 15},     fmt = "%+.0f"},
        {label = "SIZE",    i = 7, steps = {0.01, 0.05, 0.2}, fmt = "x%.2f"},
    }
    local STEP_NAMES = {"FINE", "NORMAL", "COARSE"}
    local TUNE_DEFAULT = {0, 0, 0, 0, 0, 0, 1}

    function OpenTuner(anchor)
        if IsValid(ui.tunePopup) then
            ui.tunePopup:Remove()
            return
        end
        if IsValid(ui.colourPopup) then ui.colourPopup:Remove() end
        if IsValid(ui.bodyPopup) then ui.bodyPopup:Remove() end

        local function wornList()
            local list = {}
            for _, name in ipairs(istable(ui.AppearanceTable.AAttachments) and ui.AppearanceTable.AAttachments or {}) do
                local data = isstring(name) and hg.Accessories and hg.Accessories[name]
                if data and data.model then
                    local dup
                    for _, v in ipairs(list) do if v == name then dup = true end end
                    if not dup then list[#list + 1] = name end
                end
            end
            return list
        end

        local worn = wornList()
        local selected = 1
        ui.TuneStep = ui.TuneStep or 2
        local copiedAt = 0

        local function currentName() return worn[selected] end
        local function getTune(name)
            local raw = ui.AppearanceTable.ABodygroups and ui.AppearanceTable.ABodygroups[hg.AccessoryTuneKey(name)]
            local t = hg.ParseAccessoryTune(raw)
            return t and table.Copy(t) or table.Copy(TUNE_DEFAULT)
        end
        local function setTune(name, t)
            ui.AppearanceTable.ABodygroups = ui.AppearanceTable.ABodygroups or {}
            local isDefault = true
            for i = 1, 7 do if math.abs(t[i] - TUNE_DEFAULT[i]) > 0.0001 then isDefault = false end end
            ui.AppearanceTable.ABodygroups[hg.AccessoryTuneKey(name)] = (not isDefault) and hg.EncodeAccessoryTune(t) or nil
            Sync()
        end
        local function nudge(row, dir)
            local name = currentName()
            if not name then return end
            local t = getTune(name)
            local step = row.steps[ui.TuneStep]
            if row.i == 7 then
                t[7] = math.Clamp(math.Round(t[7] + dir * step, 3), 0.25, 4)
            elseif row.i >= 4 then
                t[row.i] = math.Round(math.Clamp(t[row.i] + dir * step, -360, 360), 1)
                -- keep the turn easy to read: -180..180
                if t[row.i] > 180 then t[row.i] = t[row.i] - 360 elseif t[row.i] < -180 then t[row.i] = t[row.i] + 360 end
            else
                t[row.i] = math.Round(math.Clamp(t[row.i] + dir * step, -40, 40), 2)
            end
            setTune(name, t)
        end
        local function absoluteLine(name)
            local data = hg.Accessories[name]
            local t = getTune(name)
            local out = {'["' .. name .. '"]:'}
            for _, field in ipairs({"malepos", "fempos"}) do
                local base = data[field]
                if base then
                    local pos = base[1] + Vector(t[1], -t[2], t[3])
                    local _, ang = LocalToWorld(vector_origin, Angle(t[4], t[5], t[6]), vector_origin, base[2])
                    out[#out + 1] = string.format("%s = {Vector(%.2f, %.2f, %.2f), Angle(%.1f, %.1f, %.1f), %.3g},", field, pos.x, pos.y, pos.z, ang.p, ang.y, ang.r, (base[3] or 1) * t[7])
                end
            end
            return table.concat(out, "\n")
        end

        local catcher = vgui.Create("DButton", menu)
        ui.tuneCatcher = catcher
        catcher:SetText("")
        catcher:SetSize(ScrW(), ScrH())
        catcher.Paint = function() end
        catcher.DoClick = function()
            if IsValid(ui.tunePopup) then ui.tunePopup:Remove() end
        end
        catcher:MoveToFront()

        local pw = U(470)
        local pad = U(14)
        local selH, rowH, btnH = U(46), U(38), U(36)
        local ph = U(52) + selH + #TUNE_ROWS * rowH + U(10) + btnH + U(18)
        local ax, ay = anchor:LocalToScreen(0, anchor:GetTall() + U(8))
        local pop = vgui.Create("DPanel", menu)
        ui.tunePopup = pop
        pop:SetSize(pw, ph)
        pop:SetPos(math.Clamp(ax + anchor:GetWide() - pw, U(10), ScrW() - pw - U(10)), math.min(ay, ScrH() - ph - U(10)))
        pop:MoveToFront()
        pop.OnRemove = function()
            if IsValid(catcher) then catcher:Remove() end
        end
        pop.Paint = function(this, w, h)
            surface.SetDrawColor(11, 11, 12, 252)
            surface.DrawRect(0, 0, w, h)
            K.Outline(0, 0, w, h, Color(255, 255, 255, 70))
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, w, U(3))
            K.Text("ACCESSORY TUNER", "ZC_K_Kicker", U(18), U(28), c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if #worn == 0 then
                K.Text("WEAR AN ACCESSORY FIRST", "ZC_K_Kicker", U(18), U(80), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        end

        if #worn == 0 then
            pop:SetTall(U(110))
            return
        end

        local function makeButton(parent, x, y, w, h, getLabel, onClick, repeatable)
            local b = vgui.Create("DButton", parent)
            b:SetText("")
            b:SetCursor("hand")
            b:SetPos(x, y)
            b:SetSize(w, h)
            b.Paint = function(this, bw, bh)
                surface.SetDrawColor(this:IsHovered() and 52 or 34, this:IsHovered() and 52 or 34, this:IsHovered() and 56 or 37, 240)
                surface.DrawRect(0, 0, bw, bh)
                K.Text(getLabel(), "ZC_K_Kicker", bw / 2, bh / 2, c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                return true
            end
            b.DoClick = function() onClick() surface.PlaySound("ui/rem_select.wav") end
            if repeatable then
                -- hold to keep going
                b.Think = function(this)
                    if this:IsDown() then
                        this.HoldStart = this.HoldStart or CurTime()
                        if CurTime() - this.HoldStart > 0.4 and CurTime() >= (this.NextRepeat or 0) then
                            this.NextRepeat = CurTime() + 0.05
                            onClick()
                        end
                    else
                        this.HoldStart = nil
                    end
                end
            end
            return b
        end

        -- which accessory
        local sel = vgui.Create("DPanel", pop)
        sel:SetPos(pad, U(48))
        sel:SetSize(pw - pad * 2, selH - U(6))
        sel.Paint = function(this, w, h)
            surface.SetDrawColor(26, 26, 28, 235)
            surface.DrawRect(0, 0, w, h)
            local name = currentName()
            local data = name and hg.Accessories[name]
            K.Text(K.Fit(string.NiceName(data and data.name or name or "-"), "ZC_K_Small", w - U(150)), "ZC_K_Small", w / 2, h / 2, c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            K.Text(string.format("%02d / %02d", selected, #worn), "ZC_K_Kicker", w - U(46), h / 2, c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
        if #worn > 1 then
            for _, side in ipairs({-1, 1}) do
                local b = vgui.Create("DButton", sel)
                b:SetText("")
                b:SetCursor("hand")
                b:SetSize(U(34), selH - U(6))
                b:SetPos(side == -1 and 0 or (pw - pad * 2 - U(34)), 0)
                b.Paint = function(this, w, h)
                    DrawTriangle(w / 2, h / 2, U(11), side == 1, Color(255, 255, 255, this:IsHovered() and 255 or 170))
                    return true
                end
                b.DoClick = function()
                    selected = ((selected - 1 + side) % #worn) + 1
                    surface.PlaySound("ui/rem_select.wav")
                end
            end
        end

        local function bonemerged() local n = currentName() return n and hg.Accessories[n] and hg.Accessories[n].bonemerge end

        -- the value rows
        for index, row in ipairs(TUNE_ROWS) do
            local panel = vgui.Create("DPanel", pop)
            panel:SetPos(pad, U(48) + selH + (index - 1) * rowH)
            panel:SetSize(pw - pad * 2, rowH - U(6))
            panel.Paint = function(this, w, h)
                surface.SetDrawColor(26, 26, 28, 235)
                surface.DrawRect(0, 0, w, h)
                K.Text(row.label, "ZC_K_Kicker", U(14), h / 2, c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                if bonemerged() then
                    K.Text("FOLLOWS THE BODY", "ZC_K_Kicker", w - U(14), h / 2, c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    return
                end
                local name = currentName()
                local value = name and getTune(name)[row.i] or 0
                local changed = math.abs(value - TUNE_DEFAULT[row.i]) > 0.0001
                K.Text(string.format(row.fmt, value), "ZC_K_Small", w - U(92), h / 2, changed and color_white or c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
            for _, side in ipairs({-1, 1}) do
                local b = vgui.Create("DButton", panel)
                b:SetText("")
                b:SetCursor("hand")
                b:SetSize(U(34), rowH - U(6))
                b:SetPos(side == -1 and (pw - pad * 2 - U(150)) or (pw - pad * 2 - U(42)), 0)
                b.Paint = function(this, w, h)
                    if bonemerged() then return true end
                    DrawTriangle(w / 2, h / 2, U(11), side == 1, Color(255, 255, 255, this:IsHovered() and 255 or 170))
                    return true
                end
                local function go() if not bonemerged() then nudge(row, side) end end
                b.DoClick = function() go() surface.PlaySound("ui/rem_select.wav") end
                b.Think = function(this)
                    if this:IsDown() then
                        this.HoldStart = this.HoldStart or CurTime()
                        if CurTime() - this.HoldStart > 0.4 and CurTime() >= (this.NextRepeat or 0) then
                            this.NextRepeat = CurTime() + 0.05
                            go()
                        end
                    else
                        this.HoldStart = nil
                    end
                end
            end
        end

        -- bottom buttons
        local by = U(48) + selH + #TUNE_ROWS * rowH + U(6)
        local gap = U(8)
        local bw = math.floor((pw - pad * 2 - gap * 3) / 4)
        makeButton(pop, pad, by, bw, btnH, function() return "STEP " .. STEP_NAMES[ui.TuneStep] end, function()
            ui.TuneStep = (ui.TuneStep % 3) + 1
        end)
        makeButton(pop, pad + (bw + gap), by, bw, btnH, function() return "FLIP" end, function()
            local name = currentName()
            if not name or bonemerged() then return end
            local t = getTune(name)
            t[5] = t[5] + 180
            if t[5] > 180 then t[5] = t[5] - 360 end
            setTune(name, t)
        end)
        makeButton(pop, pad + (bw + gap) * 2, by, bw, btnH, function() return "RESET" end, function()
            local name = currentName()
            if not name then return end
            setTune(name, table.Copy(TUNE_DEFAULT))
        end)
        makeButton(pop, pad + (bw + gap) * 3, by, bw, btnH, function() return CurTime() - copiedAt < 1.5 and "COPIED" or "COPY" end, function()
            local name = currentName()
            if not name then return end
            local line = absoluteLine(name)
            SetClipboardText(line)
            print("[Static] accessory placement:\n" .. line)
            copiedAt = CurTime()
        end)
    end

    BuildPager(footer, K, function() return ui.Page, ui.PageCount or 1 end, function(delta)
        ShowPage(math.Clamp(ui.Page + delta, 1, ui.PageCount or 1))
    end)

    -- the cards
    gridArea = vgui.Create("DPanel", root)
    gridArea:Dock(FILL)
    gridArea:DockMargin(0, U(2), 0, 0)
    gridArea.Paint = function() end
    gridArea.PerformLayout = function(this, w, h)
        if w < U(100) or h < U(100) then return end -- not laid out yet
        local gap = U(12)
        local cardW = math.floor((w - gap * (CARD_COLS - 1)) / CARD_COLS)
        local cardH = math.floor((h - gap * (CARD_ROWS - 1)) / CARD_ROWS)
        for index, card in ipairs(ui.Cards) do
            if IsValid(card) then
                local col = (index - 1) % CARD_COLS
                local row = math.floor((index - 1) / CARD_COLS)
                card:SetPos(col * (cardW + gap), row * (cardH + gap))
                card:SetSize(cardW, cardH)
            end
        end
    end

    function ShowPage(page)
        ui.PageCount = math.max(1, math.ceil(#ui.Items / PER_PAGE))
        ui.Page = math.Clamp(page, 1, ui.PageCount)

        for _, card in ipairs(ui.Cards) do
            if IsValid(card) then card:Remove() end
        end
        ui.Cards = {}

        local first = (ui.Page - 1) * PER_PAGE + 1
        for index = first, math.min(#ui.Items, first + PER_PAGE - 1) do
            local card = AddCard(gridArea, ui.Items[index])
            K.FadeIn(card)
            ui.Cards[#ui.Cards + 1] = card
        end
        gridArea:InvalidateLayout(true)
    end

    function SelectTab(key, sub)
        local tab = TabByKey(key) or TABS[1]
        ui.Tab = tab.key
        ui.Sub = sub or 1
        ui.TabDef = tab

        local subs = tab.subs and tab.subs() or nil
        if ui.Sub > (subs and #subs or 1) then ui.Sub = 1 end
        RebuildSubs(subs)

        -- the showcase is a page of its own: just the big title and the outfits
        if IsValid(ui.showcaseTitle) then ui.showcaseTitle:SetVisible(tab.key == "showcase") end
        if IsValid(tabsRow) then tabsRow:SetVisible(not tab.hidden) end
        if IsValid(subsRow) then subsRow:SetVisible(not tab.hidden) end
        if IsValid(root) then root:InvalidateLayout(true) end

        ui.Items = tab.items(ui.Sub) or {}
        local count = #ui.Items
        if tab.slots then
            count = math.max(count - 1, 0) -- the "None" card is not an item
            ui.CountText = tab.slots .. " SLOTS  ·  " .. count .. " AVAILABLE"
        else
            ui.CountText = count .. (tab.key == "showcase" and " OUTFITS" or " AVAILABLE")
        end

        ui.ViewName = tab.view or "full"
        ui.CalloutText = nil

        ShowPage(1)
    end

    function RefreshTab()
        if ui.Tab then SelectTab(ui.Tab, ui.Sub) end
    end

    -- -----------------------------------------------------------------------
    -- the character: stands on the left, drag to turn it
    -- -----------------------------------------------------------------------
    local holder = menu.previewHolder
    if IsValid(holder) then
        ui.HolderW = regionW - U(20)
        ui.HolderH = H - U(190)
        ui.HolderX = math.floor((regionW - ui.HolderW) / 2)
        ui.HolderY = U(100)
        Sync() -- the new size is needed before the first frame
    end

    local rotateTop = U(96)
    local rotate = vgui.Create("DPanel", menu)
    ui.rotate = rotate
    rotate:SetPos(0, rotateTop)
    rotate:SetSize(regionW, H - rotateTop)
    rotate:SetCursor("sizewe")
    rotate.Cur = {pos = PREVIEW_VIEWS.full.pos, ang = PREVIEW_VIEWS.full.ang, fov = 30}

    function rotate:OnMousePressed(code)
        if code == MOUSE_LEFT then
            self.Dragging = true
            self.LastX = gui.MouseX()
            self:MouseCapture(true)
        elseif code == MOUSE_RIGHT then
            ui.PreviewYaw = 0
            Sync()
        end
    end

    function rotate:OnMouseReleased(code)
        if code == MOUSE_LEFT then
            self.Dragging = false
            self:MouseCapture(false)
        end
    end

    function rotate:Think()
        if self.Dragging then
            if input.IsMouseDown(MOUSE_LEFT) then
                local mx = gui.MouseX()
                ui.PreviewYaw = ((ui.PreviewYaw or 0) + (mx - (self.LastX or mx)) * 0.7) % 360
                self.LastX = mx
                Sync()
            else
                self.Dragging = false
                self:MouseCapture(false)
            end
        end

        -- smooth zoom to the part that is being edited
        local pm = IsValid(menu) and menu.previewModel
        if IsValid(pm) then
            local want = PREVIEW_VIEWS[ui.ViewName or "full"] or PREVIEW_VIEWS.full
            local cur = self.Cur
            local f = math.min(RealFrameTime() * 7, 1)
            -- fov (horizontal) that shows `seen` units from top to bottom in a picture of this shape
            local holderNow = menu.previewHolder
            local aspect = IsValid(holderNow) and (holderNow:GetWide() / math.max(holderNow:GetTall(), 1)) or 0.5
            local wantFov = 2 * math.deg(math.atan(want.seen * aspect * 0.5 / want.pos.x))
            cur.pos = LerpVector(f, cur.pos, want.pos)
            cur.ang = LerpAngle(f, cur.ang, want.ang)
            cur.fov = Lerp(f, cur.fov, wantFov)
            pm.CamPosOverride = cur.pos
            pm.LookAngOverride = cur.ang
            pm.FOVOverride = cur.fov
        end
    end

    -- markers: a square on the character for every slot; the one for the open tab lights up (not clickable)
    local MARKERS = {
        {key = "hat", label = "HAT", bones = {"ValveBiped.Bip01_Head1"}, up = 10, side = "R", z = 70},
        {key = "face", label = "FACE", bones = {"ValveBiped.Bip01_Head1"}, up = 7, fwd = 6, side = "R", z = 64},
        {key = "body", label = "BODY", bones = {"ValveBiped.Bip01_Spine2"}, side = "R", z = 50},
        {key = "pants", label = "PANTS", bones = {"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf"}, side = "R", z = 28},
        {key = "jacket", label = "JACKET", bones = {"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm"}, side = "L", z = 50},
        {key = "gloves", label = "GLOVES", bones = {"ValveBiped.Bip01_R_Hand"}, side = "L", z = 34},
        {key = "boots", label = "BOOTS", bones = {"ValveBiped.Bip01_R_Foot"}, side = "L", z = 4},
    }

    local function MarkerWorldPos(ent, m)
        local base = ent:GetPos()
        local fwd = Angle(0, ent:GetAngles().y, 0):Forward()
        local sum, n = Vector(0, 0, 0), 0
        for _, name in ipairs(m.bones) do
            local idx = ent:LookupBone(name)
            if idx then
                local pos = ent:GetBonePosition(idx)
                if pos and pos:DistToSqr(base) > 1 then
                    sum = sum + pos
                    n = n + 1
                end
            end
        end
        local p = n > 0 and (sum / n) or (base + Vector(0, 0, m.z))
        return p + fwd * (m.fwd or 0) + Vector(0, 0, m.up or 0)
    end

    -- world point -> position on the rotate panel. The preview camera has a horizontal fov and square pixels
    -- (checked against the real picture: scale = (width / 2) / tan(fov / 2) pixels per unit at depth 1)
    local function ProjectMarkers(self, pm, positions)
        local px, py = pm:LocalToScreen(0, 0)
        local pw, ph = pm:GetSize()
        local rx, ry = self:ScreenToLocal(px, py)
        local camPos, camAng = pm:GetCamPos(), pm:GetLookAng()
        local fwd, right, up = camAng:Forward(), camAng:Right(), camAng:Up()
        local scale = (pw / 2) / math.tan(math.rad(pm:GetFOV() * 0.5))

        local out = {}
        for i, pos in ipairs(positions) do
            local d = pos - camPos
            local depth = d:Dot(fwd)
            if depth > 1 then
                out[i] = {
                    x = rx + pw / 2 + d:Dot(right) / depth * scale,
                    y = ry + ph / 2 - d:Dot(up) / depth * scale + U(32), -- a little lower than the exact spot
                }
            end
        end
        return out
    end

    function rotate:DrawMarkers(w, h)
        local pm = IsValid(menu) and menu.previewModel
        local ent = IsValid(pm) and pm.Entity
        if not IsValid(ent) then return end

        local positions = {}
        for i, m in ipairs(MARKERS) do positions[i] = MarkerWorldPos(ent, m) end
        local dots = ProjectMarkers(self, pm, positions)

        surface.SetFont("ZC_AP2_Hint")
        local lh, gap = U(26), U(6)
        local items = {L = {}, R = {}}
        for i, m in ipairs(MARKERS) do
            local d = dots[i]
            if d and d.x == d.x and d.y == d.y then -- (NaN check)
                local tw = surface.GetTextSize(m.label)
                local item = {m = m, x = d.x, y = d.y, lw = tw + U(24), ly = d.y - lh / 2}
                items[m.side][#items[m.side] + 1] = item
            end
        end

        for _, side in ipairs({"L", "R"}) do
            local list = items[side]
            table.sort(list, function(a, b) return a.y < b.y end)
            local lastBottom = U(40)
            for _, it in ipairs(list) do
                -- out at the edge of the picture, away from the character
                it.lx = side == "R" and (w - it.lw - U(14)) or U(14)
                it.ly = math.max(it.ly, lastBottom)
                lastBottom = it.ly + lh + gap
            end
            -- pushed down past the bottom: pull the whole stack back up
            local overflow = lastBottom - gap - (h - U(90))
            if overflow > 0 then
                for _, it in ipairs(list) do it.ly = it.ly - overflow end
            end
        end

        for _, side in ipairs({"L", "R"}) do
            for _, it in ipairs(items[side]) do
                local active = ui.Tab == it.m.key
                local alpha = active and 255 or 150

                -- leader line
                if active then surface.SetDrawColor(255, 74, 43, 230) else surface.SetDrawColor(255, 255, 255, 80) end
                local ex = side == "R" and it.lx or (it.lx + it.lw)
                surface.DrawLine(it.x, it.y, ex, it.ly + lh / 2)

                -- the square
                if active then surface.SetDrawColor(255, 74, 43, 255) else surface.SetDrawColor(237, 237, 237, alpha) end
                surface.DrawRect(it.x - U(4), it.y - U(4), U(8), U(8))

                -- the label
                if active then
                    K.Box(it.lx, it.ly, it.lw, lh, Color(255, 74, 43))
                else
                    K.Box(it.lx, it.ly, it.lw, lh, Color(11, 11, 12, 215))
                    K.Outline(it.lx, it.ly, it.lw, lh, Color(255, 255, 255, 70))
                end
                K.Text(it.m.label, "ZC_AP2_Hint", it.lx + it.lw / 2, it.ly + lh / 2, active and c.ink or c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end

    end

    function rotate:Paint(w, h)
        K.Text("3D PREVIEW  ·  DRAG TO ROTATE", "ZC_AP2_Hint", w / 2, U(14), c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        self:DrawMarkers(w, h)

        local by = h - U(70)
        K.Text("HOLD AND DRAG", "ZC_AP2_Hint", w / 2, by, c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        DrawTriangle(w / 2 - U(92), by, U(9), false, c.dim)
        DrawTriangle(w / 2 + U(92), by, U(9), true, c.dim)
        K.Text("RIGHT CLICK  ·  FACE FRONT", "ZC_AP2_Hint", w / 2, by + U(22), Color(110, 108, 104), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    -- -----------------------------------------------------------------------
    -- showcase: opens the page of matching outfits (press again to go back to the jacket page)
    -- -----------------------------------------------------------------------
    function ToggleShowcase()
        for _, key in ipairs({"colourPopup", "bodyPopup"}) do
            if IsValid(ui[key]) then ui[key]:Remove() end
        end
        if ui.Tab == "showcase" then
            SelectTab("jacket", 1)
        else
            SelectTab("showcase", 1)
        end
    end

    -- -----------------------------------------------------------------------
    -- back to the esc menu (asks first when something is not saved)
    -- -----------------------------------------------------------------------
    local function ReturnToMenu()
        ui.Release(false)
        if IsValid(page) then
            page:AlphaTo(0, 0.2, 0, function()
                if IsValid(page) then page:Remove() end
            end)
        end
        if IsValid(menu) then
            for _, child in ipairs(menu:GetChildren()) do
                if child ~= page and not (IsValid(ui.rotate) and child == ui.rotate) then
                    child:SetVisible(true)
                    child:AlphaTo(255, 0.2, 0)
                end
            end
            if menu.ResetCurrentPanel then
                menu:ResetCurrentPanel()
            end
        end
    end

    local function ShowUnsavedPrompt()
        if IsValid(ui.prompt) then return end
        local overlay = vgui.Create("DPanel", menu)
        ui.prompt = overlay
        overlay:SetSize(ScrW(), ScrH())
        overlay:SetPos(0, 0)
        overlay:MoveToFront()
        overlay:SetAlpha(0)
        overlay:AlphaTo(255, 0.12, 0)
        overlay.Paint = function(this, w, h)
            surface.SetDrawColor(0, 0, 0, 190)
            surface.DrawRect(0, 0, w, h)
        end

        local boxW, boxH = U(560), U(220)
        local box = vgui.Create("DPanel", overlay)
        box:SetSize(boxW, boxH)
        box:Center()
        box.Paint = function(this, w, h)
            surface.SetDrawColor(11, 11, 12, 250)
            surface.DrawRect(0, 0, w, h)
            K.Outline(0, 0, w, h, Color(255, 255, 255, 70))
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, U(4), h)
            K.Text("APPEARANCE", "ZC_K_Kicker", U(28), U(28), c.label)
            K.Text("You have not saved your changes.", "ZC_K_Mid", U(28), U(70), c.text)
            K.Text("Leave without saving and your look goes back to the last saved one.", "ZC_K_Small", U(28), U(112), c.dim)
        end

        local save = K.Button(box, "Save", function()
            ApplyAppearance()
            ReturnToMenu()
        end, true)
        save:SetPos(U(28), boxH - U(62))
        local dont = K.Button(box, "Don't save", function() ReturnToMenu() end)
        dont:SetPos(U(28) + save:GetWide() + U(10), boxH - U(62))
        local cancel = K.Button(box, "Cancel", function()
            if IsValid(ui.prompt) then ui.prompt:Remove() end
        end)
        cancel:SetPos(boxW - cancel:GetWide() - U(28), boxH - U(62))
    end

    function TryExit()
        if HasUnsavedChanges() then
            ShowUnsavedPrompt()
        else
            ReturnToMenu()
        end
    end

    -- -----------------------------------------------------------------------
    -- preset browser: every saved preset, shown on a character wearing it, with what it consists of
    -- -----------------------------------------------------------------------
    local function PresetLines(at)
        local clothes = at.AClothes or {}
        local attach = at.AAttachments or {}
        local function nice(key)
            if not key or key == "" or key == "none" then return nil end
            return string.NiceName(tostring(key))
        end
        local function accessory(key)
            if not key or key == "" or key == "none" then return nil end
            local data = hg.Accessories and hg.Accessories[key]
            return string.NiceName(tostring(data and data.name or key))
        end
        local function join(...)
            local out = {}
            for i = 1, select("#", ...) do
                local value = select(i, ...)
                if value then out[#out + 1] = value end
            end
            return #out > 0 and table.concat(out, ", ") or "None"
        end
        local hands = at.ABodygroups and at.ABodygroups.HANDS
        return {
            {"MODEL", tostring(at.AModel or "?")},
            {"JACKET", nice(clothes.main) or "Default"},
            {"PANTS", nice(clothes.pants) or "Default"},
            {"BOOTS", nice(clothes.boots) or "Default"},
            {"GLOVES", nice(hands) or "Default"},
            {"HEAD", join(accessory(attach[1]), accessory(attach[4]), accessory(attach[2]), accessory(attach[5]))},
            {"BODY", join(accessory(attach[3]), accessory(attach[6]))},
        }
    end

    -- a small live character wearing a saved look
    local function AddPresetPreview(parent, at)
        local data = APmodule.PlayerModels[1][at.AModel] or APmodule.PlayerModels[2][at.AModel]
        if not data or not data.mdl then return nil end

        local view = vgui.Create("DModelPanel", parent)
        view:SetMouseInputEnabled(false)
        view:SetModel(data.mdl)
        view:SetFOV(19)
        view:SetCamPos(Vector(100, 0, 36))
        view:SetLookAt(Vector(0, 0, 36))
        view:SetAmbientLight(Color(120, 120, 124))
        view.AppearanceTable = at

        function view:LayoutEntity(ent)
            -- the field of view is horizontal: keep the same height of the picture whatever width the card gives it,
            -- so the whole character always fits (a wider card used to zoom in and cut the head / feet off)
            local pw, ph = self:GetWide(), self:GetTall()
            if pw > 0 and ph > 0 then
                local tanVertical = math.tan(math.rad(19 / 2)) / 0.40
                self:SetFOV(math.Clamp(math.deg(2 * math.atan(tanVertical * pw / ph)), 10, 60))
            end
            if not self.Prepared then
                self.Prepared = true
                for _, name in ipairs({"idle_suitcase", "idle_all_01", "reference"}) do
                    local seq = ent:LookupSequence(name)
                    if seq and seq >= 0 then
                        ent:SetSequence(seq)
                        break
                    end
                end
                ent.GetPlayerColor = function()
                    return view.PlayerVec or Vector(1, 1, 1)
                end
            end
            ent:SetAngles(Angle(0, 0, 0))
            ent:SetCycle(0)
            local ok, err = pcall(ApplyCardLook, self, ent, data, nil, at)
            if not ok and not self.LookError then
                self.LookError = true
                ErrorNoHalt("[Static] preset preview: " .. tostring(err) .. "\n")
            end
        end

        function view:PostDrawModel(ent)
            ent.StaticAccBG = at.ABodygroups
            for _, attach in ipairs(at.AAttachments or {}) do
                local accessoryData = hg.Accessories and hg.Accessories[attach]
                if accessoryData then
                    DrawAccesories(ent, ent, attach, accessoryData, false, true)
                end
            end
            ent:SetupBones()
        end

        if hg.StaticAttachGloves then
            hg.StaticAttachGloves(view, function()
                local name = at.ABodygroups and at.ABodygroups.HANDS
                return name and CsgoVariant(name) or nil
            end)
        end

        function view:OnRemove()
            local ent = self.Entity
            if IsValid(ent) and ent.modelAccess then
                for key, model in pairs(ent.modelAccess) do
                    if IsValid(model) then model:Remove() end
                    ent.modelAccess[key] = nil
                end
            end
        end

        return view
    end

    local PRESET_COLS, PRESET_ROWS = 3, 2

    function OpenPresetBrowser()
        if IsValid(ui.presets) then ui.presets:Remove() end

        local entries = {}
        local function readPresets()
            entries = {}
            for _, name in SortedPairs(GetPresetList()) do
                local at = LoadPreset(name)
                if istable(at) then
                    entries[#entries + 1] = {name = name, at = at}
                end
            end
        end
        readPresets()

        local overlay = vgui.Create("DPanel", menu)
        ui.presets = overlay
        overlay:SetSize(ScrW(), ScrH())
        overlay:SetPos(0, 0)
        overlay:MoveToFront()
        overlay:SetAlpha(0)
        overlay:AlphaTo(255, 0.15, 0)
        overlay.Paint = function(this, w, h)
            surface.SetDrawColor(0, 0, 0, 215)
            surface.DrawRect(0, 0, w, h)
        end

        local plateX, plateY = U(130), U(46)
        local plateW, plateH = ScrW() - U(260), ScrH() - U(92)
        local plate = vgui.Create("DPanel", overlay)
        plate:SetPos(plateX, plateY)
        plate:SetSize(plateW, plateH)
        plate.Paint = function(this, w, h)
            surface.SetDrawColor(11, 11, 12, 252)
            surface.DrawRect(0, 0, w, h)
            surface.SetMaterial(gradDown)
            surface.SetDrawColor(26, 26, 28, 110)
            surface.DrawTexturedRect(0, 0, w, h)
            surface.SetDrawColor(255, 74, 43, 255)
            surface.DrawRect(0, 0, U(4), h)
        end

        local inner = vgui.Create("DPanel", plate)
        inner:SetPos(U(36), U(26))
        inner:SetSize(plateW - U(72), plateH - U(52))
        inner.Paint = function() end

        local page = 1
        local pageCount = 1
        local cards = {}
        local grid

        local pHeader = K.Header(inner, "Appearance", "Presets")
        pHeader:AddButton("Save current look", function()
            SaveCurrentPreset()
        end)
        pHeader:AddButton("Close", function()
            if IsValid(overlay) then overlay:Remove() end
        end, true)

        local pFooter = vgui.Create("DPanel", inner)
        pFooter:Dock(BOTTOM)
        pFooter:SetTall(U(PAGER_H))
        pFooter:DockMargin(0, U(8), 0, 0)

        grid = vgui.Create("DPanel", inner)
        grid:Dock(FILL)
        grid:DockMargin(0, U(18), 0, 0)
        grid.Paint = function(this, w, h)
            if #entries == 0 then
                K.Text("NO PRESETS YET", "ZC_K_Mid", w / 2, h / 2 - U(20), c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                K.Text("Press SAVE CURRENT LOOK to keep what you are wearing now.", "ZC_K_Small", w / 2, h / 2 + U(20), c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end

        local function showPage(newPage)
            pageCount = math.max(1, math.ceil(#entries / (PRESET_COLS * PRESET_ROWS)))
            page = math.Clamp(newPage, 1, pageCount)
            for _, card in ipairs(cards) do
                if IsValid(card) then card:Remove() end
            end
            cards = {}

            local per = PRESET_COLS * PRESET_ROWS
            local first = (page - 1) * per + 1
            for index = first, math.min(#entries, first + per - 1) do
                local entry = entries[index]
                local card = vgui.Create("DPanel", grid)
                card.Hover = 0
                card.DeleteArmed = 0
                card.UpdateArmed = 0
                local lines = PresetLines(entry.at)
                local previewW

                local view = AddPresetPreview(card, entry.at)

                card.PerformLayout = function(this, w, h)
                    previewW = math.floor(w * 0.36)
                    if IsValid(view) then
                        view:SetPos(U(10), U(10))
                        view:SetSize(previewW, h - U(20))
                    end
                    if this.LoadButton and this.UpdateButton and this.DeleteButton then
                        local bx = previewW + U(24)
                        local bw = w - bx - U(14)
                        local third = math.floor((bw - U(16)) / 3)
                        this.LoadButton:SetPos(bx, h - U(52))
                        this.LoadButton:SetSize(third, U(38))
                        this.UpdateButton:SetPos(bx + third + U(8), h - U(52))
                        this.UpdateButton:SetSize(third, U(38))
                        this.DeleteButton:SetPos(bx + (third + U(8)) * 2, h - U(52))
                        this.DeleteButton:SetSize(bw - (third + U(8)) * 2, U(38))
                    end
                end

                card.Think = function(this)
                    this.Hover = LerpFT(0.2, this.Hover or 0, this:IsHovered() and 1 or 0)
                    if this.DeleteArmed > 0 and CurTime() > this.DeleteArmed then this.DeleteArmed = 0 end
                    if this.UpdateArmed > 0 and CurTime() > this.UpdateArmed then this.UpdateArmed = 0 end
                end

                card.Paint = function(this, w, h)
                    local v = Lerp(this.Hover, 26, 34)
                    surface.SetDrawColor(v, v, v + 2, 250)
                    surface.DrawRect(0, 0, w, h)
                    surface.SetDrawColor(10, 10, 12, 255)
                    surface.DrawRect(U(10), U(10), previewW or U(100), h - U(20))
                    surface.SetMaterial(gradDown)
                    surface.SetDrawColor(66, 60, 56, 70)
                    surface.DrawTexturedRect(U(10), U(10), previewW or U(100), h - U(20))
                    K.Outline(0, 0, w, h, Color(255, Lerp(this.Hover or 0, 255, 74), Lerp(this.Hover or 0, 255, 43), 25 + 110 * (this.Hover or 0)))

                    local tx = (previewW or U(100)) + U(24)
                    local tw = w - tx - U(14)
                    K.Text(K.Fit(entry.name, "ZC_K_Mid", tw), "ZC_K_Mid", tx, U(28), c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    if entry.at.AName and entry.at.AName ~= "" then
                        K.Text(K.Fit(string.upper(entry.at.AName), "ZC_AP2_Cap", tw), "ZC_AP2_Cap", tx, U(54), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    end
                    surface.SetDrawColor(255, 255, 255, 40)
                    surface.DrawRect(tx, U(70), tw, 1)

                    local y = U(86)
                    for _, line in ipairs(lines) do
                        K.Text(line[1], "ZC_AP2_Cap", tx, y, c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                        K.Text(K.Fit(line[2], "ZC_K_Small", tw - U(78)), "ZC_K_Small", tx + U(78), y, c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                        y = y + U(30)
                    end
                end

                card.LoadButton = K.Button(card, "Load", function()
                    local at = LoadPreset(entry.name)
                    if at then
                        UpdateAppearance(at)
                        RefreshTab()
                        surface.PlaySound("buttons/button14.wav")
                        notification.AddLegacy("Preset '" .. entry.name .. "' loaded!", NOTIFY_GENERIC, 3)
                        if IsValid(overlay) then overlay:Remove() end
                    else
                        surface.PlaySound("buttons/button10.wav")
                        notification.AddLegacy("Failed to load preset!", NOTIFY_ERROR, 3)
                    end
                end, true)

                -- Update: overwrites this preset with the look you are wearing right now (asks once)
                card.UpdateButton = K.Button(card, "Update", function()
                    if card.UpdateArmed > 0 then
                        SavePreset(entry.name, ui.AppearanceTable)
                        surface.PlaySound("buttons/button14.wav")
                        notification.AddLegacy("Preset '" .. entry.name .. "' updated!", NOTIFY_GENERIC, 3)
                        readPresets()
                        showPage(page)
                    else
                        card.UpdateArmed = CurTime() + 2.5
                    end
                end)
                local updatePaint = card.UpdateButton.Paint
                card.UpdateButton.Paint = function(this, w, h)
                    this.Label = card.UpdateArmed > 0 and "Sure?" or "Update"
                    return updatePaint(this, w, h)
                end

                card.DeleteButton = K.Button(card, "Delete", function()
                    if card.DeleteArmed > 0 then
                        DeletePreset(entry.name)
                        surface.PlaySound("buttons/button15.wav")
                        readPresets()
                        showPage(page)
                    else
                        card.DeleteArmed = CurTime() + 2.5
                    end
                end)
                local deletePaint = card.DeleteButton.Paint
                card.DeleteButton.Paint = function(this, w, h)
                    this.Label = card.DeleteArmed > 0 and "Sure?" or "Delete"
                    return deletePaint(this, w, h)
                end

                cards[#cards + 1] = card
                K.FadeIn(card)
            end
            grid:InvalidateLayout(true)
        end

        grid.PerformLayout = function(this, w, h)
            if w < U(100) or h < U(100) then return end
            local gap = U(14)
            local cardW = math.floor((w - gap * (PRESET_COLS - 1)) / PRESET_COLS)
            local cardH = math.floor((h - gap * (PRESET_ROWS - 1)) / PRESET_ROWS)
            for index, card in ipairs(cards) do
                if IsValid(card) then
                    card:SetPos(((index - 1) % PRESET_COLS) * (cardW + gap), math.floor((index - 1) / PRESET_COLS) * (cardH + gap))
                    card:SetSize(cardW, cardH)
                end
            end
        end

        BuildPager(pFooter, K, function() return page, pageCount end, function(delta)
            showPage(math.Clamp(page + delta, 1, pageCount))
        end, function()
            return #entries .. (#entries == 1 and " PRESET" or " PRESETS") .. "  ·  LOAD PUTS A LOOK ON YOUR CHARACTER, SAVE KEEPS IT"
        end)

        -- saving a preset from here refreshes the list
        showPage(1)
        overlay.Think = function(this)
            -- a new preset file appeared (saved from the dialog): pick it up
            if CurTime() > (this.NextScan or 0) then
                this.NextScan = CurTime() + 1
                local names = GetPresetList()
                if #names ~= #entries then
                    readPresets()
                    showPage(page)
                end
            end
        end
    end

    -- -----------------------------------------------------------------------
    -- go
    -- -----------------------------------------------------------------------
    savedSnapshot = BuildComparableAppearanceTable(ui.AppearanceTable)
    menu.AppearanceUI = ui
    hg.StaticAppearancePreview = menu.previewModel
    if menu.UseAppearanceMenuMusic then menu:UseAppearanceMenuMusic() end

    -- the dock removes this panel when it closes: make sure the character is released even then
    root.OnRemove = function()
        ui.Release(false)
    end

    local returnButton = K.Button(page, "Return", function() TryExit() end)
    returnButton:SetPos(U(40), U(34))
    ui.returnButton = returnButton

    ui.SelectTab = SelectTab
    ui.ShowPage = ShowPage
    ui.Sync = Sync

    Sync()
    SelectTab("model", 1)
    return ui
end

function hg.StaticApperanceMenu(ParentPanel)
    if hg.Appearance.PrecacheModels then
        hg.Appearance.PrecacheModels()
    end

    local function build()
        if not IsValid(ParentPanel) then return end
        -- the page belongs to the esc menu: its panel is the parent (or the grandparent when it is docked)
        local menu = ParentPanel:GetParent()
        if IsValid(menu) and not menu.IsStaticMenuPanel then menu = menu:GetParent() end
        if not IsValid(menu) then
            ErrorNoHalt("[Static] appearance page: could not find the esc menu (needs to be opened from the esc menu)\n")
            return
        end
        if menu.AppearanceUI and menu.AppearanceUI.Release then
            menu.AppearanceUI.Release(false)
        end
        BuildAppearancePage(ParentPanel, menu)
    end

    -- the shop data decides which accessories this player owns, so it is asked for first
    if hg.PointShop and hg.PointShop.SendNET then
        hg.PointShop:SendNET("SendPointShopVars", nil, function() build() end)
    else
        build()
    end
end

-- Anything that still asks for the old name gets this menu too (the esc menu itself calls hg.StaticApperanceMenu,
-- so another addon replacing hg.CreateApperanceMenu later cannot take the menu over).
hg.CreateApperanceMenu = hg.StaticApperanceMenu
hg.StaticMenu = hg.StaticMenu or {}
hg.StaticMenu.DrawAppearance = hg.StaticApperanceMenu

concommand.Add("hg_static_appearance_menu",function()
    print('use esc menu')
end)


-- console helper: prints every glove name the menu can see (use it if CS:GO gloves are missing from the menu)
concommand.Add("static_list_gloves", function()
    local hands = hg.Appearance and hg.Appearance.Bodygroups and hg.Appearance.Bodygroups["HANDS"]
    if not hands then print("[Static] no HANDS bodygroup table") return end
    for sex, list in pairs(hands) do
        print("[Static] gloves for sex " .. tostring(sex) .. ":")
        for name, entry in SortedPairs(list) do
            if istable(entry) then
                print(string.format("   %s   [1]=%s [2]=%s ID=%s", tostring(name), tostring(entry[1]), tostring(entry[2]), tostring(entry["ID"])))
            else
                print("   " .. tostring(name) .. "   " .. tostring(entry))
            end
        end
    end
end)


-- prints every bodygroup of your player model and of the appearance preview with its option names (console: static_bodygroups)
concommand.Add("static_bodygroups", function()
    local function dump(label, ent)
        if not IsValid(ent) then MsgC(Color(255, 120, 120), "[Static] ", label, ": no entity\n") return end
        MsgC(Color(120, 220, 255), "[Static] ", label, " (", tostring(ent:GetModel()), ")\n")
        for _, bg in ipairs(ent:GetBodyGroups()) do
            local options = {}
            for i = 0, #bg.submodels do options[#options + 1] = i .. "=" .. tostring(bg.submodels[i]) end
            MsgC(color_white, string.format("  [%d] %s  ->  %s\n", bg.id or -1, tostring(bg.name), table.concat(options, ", ")))
        end
    end
    dump("player", LocalPlayer())
    local pm = hg.StaticAppearancePreview
    if IsValid(pm) then dump("preview", pm:GetEntity()) end
end)
