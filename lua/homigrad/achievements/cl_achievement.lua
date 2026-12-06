hg.achievements = hg.achievements or {}
hg.achievements.achievements_data = hg.achievements.achievements_data or {}
hg.achievements.achievements_data.player_achievements = hg.achievements.achievements_data.player_achievements or {}
hg.achievements.achievements_data.created_achevements = {}

hg.achievements.MenuPanel = hg.achievements.MenuPanel or nil

local achievement_active_key

concommand.Add("hg_achievements", function()
    print("use esc menu")
end)

local function MenuUnit(num)
    return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local function AchievementFontName()
    return "Arial"
end

local function CreateAchievementFonts()
    local scale = math.min(ScrW(), ScrH()) / 1000
    local usefont = AchievementFontName()

    surface.CreateFont("ZCity_Ach_Title", {
        font = usefont,
        size = math.max(18, math.floor(34 * scale)),
        weight = 300
    })

    surface.CreateFont("ZCity_Ach_Medium", {
        font = usefont,
        size = math.max(16, math.floor(26 * scale)),
        weight = 300
    })

    surface.CreateFont("ZCity_Ach_Small", {
        font = usefont,
        size = math.max(14, math.floor(20 * scale)),
        weight = 300
    })

    surface.CreateFont("ZCity_Ach_Tiny", {
        font = usefont,
        size = math.max(12, math.floor(16 * scale)),
        weight = 300
    })
end

hook.Add("OnScreenSizeChanged", "ZCity_Achievement_Fonts", CreateAchievementFonts)
CreateAchievementFonts()

local SOUND_ACH_CLICK = "ui/rem_click.wav"
local SOUND_ACH_SELECT = "ui/rem_select.wav"
local SOUND_TYPEWRITER = "shitty/tap-resonant.wav"
local SOUND_TYPEWRITER_LEVEL = 55
local SOUND_TYPEWRITER_VOLUME = 0.25
local SOUND_TYPEWRITER_PITCH = 102

local function PlayTypewriterSound() end

local achievement_header_height = 70
local achievement_color_white = Color(255,255,255,240)
local achievement_color_dim = Color(60,60,60,180)
local achievement_color_text = Color(225,225,225)
local achievement_color_text_dim = Color(160,160,160)
local achievement_color_accent = Color(235,235,238)
local achievement_gradient_right = Color(18,18,18,65)
local achievement_overlay = Color(100,100,100,35)
local achievement_bg = Color(14,14,16,238)
local achievement_card = Color(26,26,28,150)
local achievement_card_strong = Color(18,18,20,150)
local achievement_border = Color(255,255,255,90)
local achievement_placeholder = Material("homigrad/vgui/models/star.png", "smooth")
local gradient_u = Material("vgui/gradient-u")
local tex_gradient_d = surface.GetTextureID("vgui/gradient-d")
local tex_gradient_r = surface.GetTextureID("vgui/gradient-r")
local tex_gradient_l = surface.GetTextureID("vgui/gradient-l")
local achievement_transition_fade_time = 0.15
local achievement_transition_slide_speed = 8
local achievement_transition_list_offset = 180
local achievement_transition_detail_offset = 180
local achievement_return_offset = 180

local function AchievementGetLocalTable()
    if not hg or not hg.achievements or not hg.achievements.GetLocalAchievements then
        return {}
    end
    return hg.achievements.GetLocalAchievements() or {}
end

local function AchievementGetSortedEntries()
    local created = hg and hg.achievements and hg.achievements.achievements_data and hg.achievements.achievements_data.created_achevements or {}
    local localach = AchievementGetLocalTable()
    local entries = {}

    for key, ach in pairs(created or {}) do
        local startValue = tonumber(ach.start_value) or 0
        local neededValue = math.max(tonumber(ach.needed_value) or 1, 1)
        local currentValue = localach[key] and tonumber(localach[key].value) or startValue
        local denominator = math.max(neededValue - startValue, 1)
        local normalized = math.Clamp((currentValue - startValue) / denominator, 0, 1)
        local completed = currentValue >= neededValue
        local percent = math.Clamp(math.Round(normalized * 100), 0, 100)

        entries[#entries + 1] = {
            key = key,
            data = ach,
            name = tostring(ach.name or "Achievement"),
            description = tostring(ach.description or ""):gsub("\\n", "\n"),
            image = isstring(ach.img) and Material(ach.img, "smooth") or ach.img or achievement_placeholder,
            current = currentValue,
            needed = neededValue,
            progress = normalized,
            percent = percent,
            completed = completed,
            status = completed and "Completed" or (percent > 0 and "In Progress" or "Locked")
        }
    end

    table.sort(entries, function(a, b)
        if a.completed ~= b.completed then
            return a.completed and not b.completed
        end
        if a.progress ~= b.progress then
            return a.progress > b.progress
        end
        return a.name < b.name
    end)

    return entries
end

local function AchievementCreateReturnButton(sidebar, ParentPanel)
    local backBtn = vgui.Create("DLabel", sidebar)
    backBtn:SetVisible(not ParentPanel.IsDocked)
    backBtn:Dock(BOTTOM)
    backBtn:DockMargin(MenuUnit(15), MenuUnit(2), 0, MenuUnit(20))
    backBtn:SetFont("ZCity_Ach_Small")
    backBtn:SetTextColor(achievement_color_text)
    backBtn:SetText(string.rep("#", #"<- Return"))
    backBtn:SetMouseInputEnabled(true)
    backBtn:SizeToContents()
    backBtn:SetTall(MenuUnit(42))
    backBtn.OpenTime = CurTime()
    backBtn.HoverLerp = 0
    backBtn.LineLerp = 0
    backBtn.EnterLerp = 0

    function backBtn:DoClick()
        surface.PlaySound(SOUND_ACH_CLICK)
        if IsValid(ParentPanel) then
            local luaMenu = ParentPanel:GetParent()
            ParentPanel:AlphaTo(0, 0.2, 0, function()
                if IsValid(ParentPanel) then ParentPanel:Remove() end
            end)
            if IsValid(luaMenu) then
                for _, child in ipairs(luaMenu:GetChildren()) do
                    if child ~= ParentPanel then
                        child:SetVisible(true)
                        child:AlphaTo(255, 0.2, 0)
                    end
                end
                if luaMenu.panelparrent then
                    luaMenu.panelparrent = vgui.Create("DPanel", luaMenu)
                    luaMenu.panelparrent:SetPos(0, 0)
                    luaMenu.panelparrent:SetSize(ScrW(), ScrH())
                    luaMenu.panelparrent:MoveToFront()
                    luaMenu.panelparrent:SetMouseInputEnabled(false)
                    luaMenu.panelparrent.Paint = function() end
                end
                if luaMenu.ResetCurrentPanel then
                    luaMenu:ResetCurrentPanel()
                end
            else
                ParentPanel:Remove()
            end
        end
    end

    function backBtn:Think()
        local isHovered = self:IsHovered()
        self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, isHovered and 1 or 0)
        self.LineLerp = LerpFT(0.2, self.LineLerp or 0, isHovered and 1 or 0)
        self.EnterLerp = LerpFT(0.18, self.EnterLerp or 0, 1)
        self:DockMargin(
            math.Round(Lerp(self.EnterLerp or 0, -MenuUnit(achievement_return_offset), MenuUnit(15))),
            MenuUnit(2),
            0,
            MenuUnit(20)
        )
        local elapsed = CurTime() - self.OpenTime
        local charsToShow = math.floor(elapsed * 1000)
        local target = "<- Return"
        local len = #target
        if charsToShow > len then charsToShow = len end
        if self.TypewriterTarget ~= target then
            self.TypewriterTarget = target
            self.LastTypewriterChars = 0
        end
        if charsToShow > 0 and charsToShow > (self.LastTypewriterChars or 0) then
            PlayTypewriterSound()
        end
        self.LastTypewriterChars = charsToShow
        local ntxt = ""
        for i = 1, len do
            if i <= charsToShow then
                ntxt = ntxt .. target:sub(i, i)
            else
                ntxt = ntxt .. "#"
            end
        end
        if self:GetText() ~= ntxt then
            self:SetText(ntxt)
            self:SizeToContents()
        end
    end

    function backBtn:Paint(w, h)
        local isHovered = self:IsHovered()
        local flash = isHovered and (0.5 + 0.5 * math.sin(CurTime() * 10)) or 0
        local textColor = achievement_color_text
        local outlineColor = Color(0, 0, 0, 255)
        if isHovered then
            local v = 175 + flash * 80
            textColor = Color(v, v, v, 255)
            local inv = 255 - v
            outlineColor = Color(inv, inv, inv, 255)
        end
        surface.SetFont(self:GetFont())
        local tw, th = surface.GetTextSize(self:GetText())
        local scale = 1 + (self.HoverLerp or 0) * 0.008
        local matrix = Matrix()
        matrix:Translate(Vector(0, h * (1 - scale) * 0.5, 0))
        matrix:Scale(Vector(scale, scale, 1))
        cam.PushModelMatrix(matrix)
        draw.SimpleText(self:GetText(), self:GetFont(), 0, h / 2, textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if self.LineLerp and self.LineLerp > 0.01 then
            surface.SetDrawColor(255, 255, 255, 255 * self.LineLerp)
            surface.DrawRect(0, h / 2 + th / 2, tw * self.LineLerp, math.max(1, MenuUnit(1)))
        end
        cam.PopModelMatrix()
        return true
    end

    return backBtn
end

local function AchievementCreateHeaderReturnButton(parent, ParentPanel)
    local backBtn = vgui.Create("DLabel", parent)
    backBtn:SetVisible(not ParentPanel.IsDocked)
    backBtn:SetFont("ZCity_Ach_Small")
    backBtn:SetTextColor(achievement_color_text)
    backBtn:SetText(string.rep("#", #"<- Return"))
    backBtn:SetMouseInputEnabled(true)
    backBtn:SizeToContents()
    backBtn:SetTall(MenuUnit(42))
    backBtn.OpenTime = CurTime()
    backBtn.HoverLerp = 0
    backBtn.LineLerp = 0

    function backBtn:DoClick()
        surface.PlaySound(SOUND_ACH_CLICK)
        if IsValid(ParentPanel) then
            local luaMenu = ParentPanel:GetParent()
            ParentPanel:AlphaTo(0, 0.2, 0, function()
                if IsValid(ParentPanel) then ParentPanel:Remove() end
            end)
            if IsValid(luaMenu) then
                for _, child in ipairs(luaMenu:GetChildren()) do
                    if child ~= ParentPanel then
                        child:SetVisible(true)
                        child:AlphaTo(255, 0.2, 0)
                    end
                end
                if luaMenu.panelparrent then
                    luaMenu.panelparrent = vgui.Create("DPanel", luaMenu)
                    luaMenu.panelparrent:SetPos(0, 0)
                    luaMenu.panelparrent:SetSize(ScrW(), ScrH())
                    luaMenu.panelparrent:MoveToFront()
                    luaMenu.panelparrent:SetMouseInputEnabled(false)
                    luaMenu.panelparrent.Paint = function() end
                end
                if luaMenu.ResetCurrentPanel then
                    luaMenu:ResetCurrentPanel()
                end
            else
                ParentPanel:Remove()
            end
        end
    end

    function backBtn:Think()
        local isHovered = self:IsHovered()
        self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, isHovered and 1 or 0)
        self.LineLerp = LerpFT(0.2, self.LineLerp or 0, isHovered and 1 or 0)
        local elapsed = CurTime() - self.OpenTime
        local charsToShow = math.floor(elapsed * 1000)
        local target = "<- Return"
        local len = #target
        if charsToShow > len then charsToShow = len end
        if self.TypewriterTarget ~= target then
            self.TypewriterTarget = target
            self.LastTypewriterChars = 0
        end
        if charsToShow > 0 and charsToShow > (self.LastTypewriterChars or 0) then
            PlayTypewriterSound()
        end
        self.LastTypewriterChars = charsToShow
        local ntxt = ""
        for i = 1, len do
            if i <= charsToShow then
                ntxt = ntxt .. target:sub(i, i)
            else
                ntxt = ntxt .. "#"
            end
        end
        if self:GetText() ~= ntxt then
            self:SetText(ntxt)
            self:SizeToContents()
        end
    end

    function backBtn:Paint(w, h)
        local isHovered = self:IsHovered()
        local flash = isHovered and (0.5 + 0.5 * math.sin(CurTime() * 10)) or 0
        local textColor = achievement_color_text
        local outlineColor = Color(0, 0, 0, 255)
        if isHovered then
            local v = 175 + flash * 80
            textColor = Color(v, v, v, 255)
            local inv = 255 - v
            outlineColor = Color(inv, inv, inv, 255)
        end
        surface.SetFont(self:GetFont())
        local tw, th = surface.GetTextSize(self:GetText())
        local scale = 1 + (self.HoverLerp or 0) * 0.008
        local matrix = Matrix()
        matrix:Translate(Vector(0, h * (1 - scale) * 0.5, 0))
        matrix:Scale(Vector(scale, scale, 1))
        cam.PushModelMatrix(matrix)
        draw.SimpleText(self:GetText(), self:GetFont(), 0, h / 2, textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if self.LineLerp and self.LineLerp > 0.01 then
            surface.SetDrawColor(255, 255, 255, 255 * self.LineLerp)
            surface.DrawRect(0, h / 2 + th / 2, tw * self.LineLerp, math.max(1, MenuUnit(1)))
        end
        cam.PopModelMatrix()
        return true
    end

    return backBtn
end

local function AchievementGetMarqueeOffset(text, fontName, availableWidth, rowWidth)
    surface.SetFont(fontName)
    local textWidth = surface.GetTextSize(text or "")
    if textWidth <= availableWidth then
        return 0, textWidth
    end

    local overflow = textWidth - availableWidth
    local pause = 0.8
    local travelTime = math.max(overflow / 45, 1.6)
    local cycle = pause + travelTime + pause + travelTime
    local t = CurTime() + (rowWidth or 0) * 0.0005
    local progress = t % cycle

    if progress < pause then
        return 0, textWidth
    end

    progress = progress - pause
    if progress < travelTime then
        return -overflow * (progress / travelTime), textWidth
    end

    progress = progress - travelTime
    if progress < pause then
        return -overflow, textWidth
    end

    progress = progress - pause
    return -overflow * (1 - progress / travelTime), textWidth
end

function hg.DrawAchievmentsMenu(ParentPanel)
    if not IsValid(ParentPanel) then return end

    hg.achievements.LoadAchievements()

    if IsValid(hg.achievements.MenuPanel) then
        hg.achievements.MenuPanel:Remove()
        hg.achievements.MenuPanel = nil
    end

    local K = hg.UIKit
    local U = K.U
    local kc = K.c

    K.FadeIn(ParentPanel)
    ParentPanel.Paint = function() end

    local root = vgui.Create("DPanel", ParentPanel)
    root:Dock(FILL)
    root.Paint = function() end
    root.Filter = "all"
    hg.achievements.MenuPanel = root

    local header = K.Header(root, "Achievements", "Progress")
    local footer = K.Footer(root, "", "Completed ones first")

    local function AddFilter(label, key)
        local btn = header:AddButton(label, function() root.Filter = key root:UpdateValues() end)
        local baseThink = btn.Think
        btn.Think = function(self)
            baseThink(self)
            self.Primary = root.Filter == key
        end
    end
    AddFilter("All", "all")
    AddFilter("Completed", "done")
    AddFilter("In progress", "open")

    local scroll = vgui.Create("DScrollPanel", root)
    scroll:Dock(FILL)
    scroll:DockMargin(0, U(16), 0, U(8))
    K.SkinScroll(scroll)

    function root:UpdateValues()
        scroll:Clear()
        local entries = AchievementGetSortedEntries()

        local done = 0
        for _, entry in ipairs(entries) do
            if entry.completed then done = done + 1 end
        end
        footer.Left = done .. " of " .. #entries .. " completed"

        for _, entry in ipairs(entries) do
            if self.Filter == "done" and not entry.completed then continue end
            if self.Filter == "open" and entry.completed then continue end

            local row = vgui.Create("DPanel", scroll)
            row:Dock(TOP)
            row:DockMargin(0, 0, U(14), U(8))
            row:SetTall(U(92))
            row.Hover = 0
            row.Paint = function(self, w, h)
                self.Hover = LerpFT(0.2, self.Hover, self:IsHovered() and 1 or 0)
                local v = 28 + 12 * self.Hover
                surface.SetDrawColor(v, v, v + 3, 235)
                surface.DrawRect(0, 0, w, h)
                if entry.completed then K.Box(0, 0, U(3), h, kc.white) end

                local dim = entry.completed and 255 or 120
                surface.SetMaterial(entry.image)
                surface.SetDrawColor(dim, dim, dim, 255)
                surface.DrawTexturedRect(U(20), U(14), U(64), U(64))

                local textX = U(106)
                local textW = w - textX - U(250)
                K.Text(K.Fit(entry.name, "ZC_K_Text", textW), "ZC_K_Text", textX, U(14), entry.completed and kc.text or kc.label)
                if self.DescW ~= textW then
                    self.DescW = textW
                    self.DescLines = K.Wrap(entry.description, "ZC_K_Small", textW, 3)
                end
                for i, line in ipairs(self.DescLines or {}) do
                    K.Text(line, "ZC_K_Small", textX, U(42) + (i - 1) * U(16), kc.dim)
                end

                local barW = U(190)
                local barX = w - barW - U(20)
                K.Text(string.upper(entry.status), "ZC_K_Kicker", barX, U(20), entry.completed and kc.text or kc.dim)
                K.Text(entry.percent .. "%", "ZC_K_Kicker", barX + barW, U(20), kc.label, TEXT_ALIGN_RIGHT)
                K.Box(barX, U(44), barW, U(6), Color(255, 255, 255, 36))
                K.Box(barX, U(44), math.floor(barW * entry.progress), U(6), kc.white)
                if entry.needed > 1 then
                    K.Text(math.floor(entry.current) .. " / " .. math.floor(entry.needed), "ZC_K_Kicker", barX + barW, U(58), kc.dim, TEXT_ALIGN_RIGHT)
                end
            end
        end
    end

    root:UpdateValues()
end

hg.StaticMenu = hg.StaticMenu or {}
hg.StaticMenu.DrawAchievements = hg.DrawAchievmentsMenu

local time_wait = 0
function hg.achievements.LoadAchievements()
    if time_wait > CurTime() then return end
    time_wait = CurTime() + 2

    net.Start("req_ach")
    net.SendToServer()
end

function hg.achievements.GetLocalAchievements()
    return hg.achievements.achievements_data.player_achievements[tostring(LocalPlayer():SteamID())]
end

net.Receive("req_ach",function()
    hg.achievements.achievements_data.created_achevements = net.ReadTable()
    hg.achievements.achievements_data.player_achievements[tostring(LocalPlayer():SteamID())] = net.ReadTable()
    
    if IsValid(hg.achievements.MenuPanel) then
        hg.achievements.MenuPanel:UpdateValues()
    end
end)

hg.achievements.NewAchievements = hg.achievements.NewAchievements or {}
local AchTable = hg.achievements.NewAchievements 
net.Receive("hg_NewAchievement",function()
    local Ach = {time = CurTime() + 7.5,name = net.ReadString(),img = net.ReadString()}
    table.insert(AchTable,1,Ach)
	surface.PlaySound("homigrad/vgui/achievement_earned.wav")
end)

local ach_clr1 , ach_clr2 = Color(40,40,44), Color(24,24,26)
hook.Add("HUDPaint","hg_NewAchievement", function()
    local frametime = FrameTime() * 10
    for i = 1, #AchTable do
        local ach = AchTable[i]
        if not ach then continue end
        local txt = "Achievement! "..ach.name
        ach.img = isstring(ach.img) and Material(ach.img) or ach.img
        local wt, _ = surface.GetTextSize(txt)

        ach.Lerp = Lerp( frametime, ach.Lerp or 0, math.min( ach.time - CurTime(), 1 ) * i )
        WSize, HSize = (ScrW() * 0.1) + (wt), ScrH() * 0.05
        local HPos = ScrH() - ( HSize * ach.Lerp )
        draw.RoundedBox( 0, 2, HPos + 2, WSize - 4, HSize - 4, ach_clr2 )
		
		surface.SetDrawColor(70, 70, 74, 255)
		surface.SetMaterial(gradient_u)
		surface.DrawTexturedRect( 0, HPos, WSize, HSize )
	
		surface.SetDrawColor( 215, 215, 220, 255)
		surface.DrawOutlinedRect( 0, HPos, WSize, HSize, 2.5 )

        surface.SetFont("HomigradFontMedium")
        surface.SetTextColor(255,255,255)
        surface.SetTextPos(HSize*1.25,(HPos + ( HSize/2 ) - ( HSize/4 )) )
        surface.DrawText(txt)
        surface.SetDrawColor(255,255,255)
        surface.SetMaterial(ach.img)
        surface.DrawTexturedRect(2,HPos+2,HSize-4,HSize-4)
        if ach.time < CurTime() then 
            table.remove(AchTable,i)
        end
    end
end)
