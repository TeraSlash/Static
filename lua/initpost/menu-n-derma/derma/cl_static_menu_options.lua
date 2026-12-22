hg.settings = hg.settings or {}
hg.settings.tbl = hg.settings.tbl or {}

-- Subsections: hg.settings:Sub("Category", "Name") starts a subsection; every AddOpt for that category after it belongs to it
-- (shown under a header of its own). A category with subsections lists its options in the order they were added.
hg.settings.subCurrent = hg.settings.subCurrent or {}
hg.settings.subIndex = hg.settings.subIndex or {}
hg.settings.seq = hg.settings.seq or 0

function hg.settings:Sub( strCategory, strName )
    self.subCurrent[strCategory] = strName
    self.subIndex[strCategory] = self.subIndex[strCategory] or {}
    if strName and not self.subIndex[strCategory][strName] then
        local n = 0
        for _ in pairs(self.subIndex[strCategory]) do n = n + 1 end
        self.subIndex[strCategory][strName] = n + 1
    end
end

function hg.settings:AddOpt( strCategory, strConVar, strTitle, bDecimals, bString, category, tblRange )
    self.tbl[strCategory] = self.tbl[strCategory] or {}
    self.seq = self.seq + 1
    local sub = self.subCurrent[strCategory]
    -- [8] = subsection name, [9] = subsection number, [10] = order added
    self.tbl[strCategory][strConVar] = { strCategory, strConVar, strTitle, bDecimals or false, bString or false, category, tblRange,
        sub, sub and self.subIndex[strCategory][sub] or 0, self.seq }
end
local hg_firstperson_death = CreateClientConVar("hg_firstperson_death", "0", true, false, "Toggle first-person death camera view", 0, 0)
local hg_font_default = "Lora"
local hg_font = ConVarExists("hg_font") and GetConVar("hg_font") or CreateClientConVar("hg_font", hg_font_default, true, false, "change every text font to selected because ui customization is cool")
local hg_oldradialmenu = CreateClientConVar("hg_oldradialmenu", "0", true, false, "use the old radial menu style", 0, 1)
local hg_nojogging = CreateClientConVar("hg_nojogging", "0", true, true, "Automatically sprint when holding shift.", 0, 1)
local hg_gollavo_headshot_effect = ConVarExists("hg_gollavo_headshot_effect") and GetConVar("hg_gollavo_headshot_effect") or CreateClientConVar("hg_gollavo_headshot_effect", "1", true, false, "Enable Gollavo headshot effect", 0, 1)
local hg_reduce_screeneffects = ConVarExists("hg_reduce_screeneffects") and GetConVar("hg_reduce_screeneffects") or CreateClientConVar("hg_reduce_screeneffects", "0", true, false, "Reduce screen shader effects by 50%", 0, 1)

local function ForceHGFirstPersonDeath()
	if hg_firstperson_death:GetString() != "0" then
		RunConsoleCommand("hg_firstperson_death", "0")
	end
end

local function ForceHGFont()
	if hg_font:GetString() != hg_font_default then
		RunConsoleCommand("hg_font", hg_font_default)
	end
end

ForceHGFirstPersonDeath()
ForceHGFont()

cvars.AddChangeCallback("hg_firstperson_death", function(_, _, newValue)
	if newValue != "0" then
		RunConsoleCommand("hg_firstperson_death", "0")
	end
end, "hg_firstperson_death_lock")

cvars.AddChangeCallback("hg_font", function(_, _, newValue)
	if newValue != hg_font_default then
		RunConsoleCommand("hg_font", hg_font_default)
	end
end, "hg_font_lock")

hook.Add("InitPostEntity", "hg_font_force_join", function()
	ForceHGFirstPersonDeath()
	ForceHGFont()
	timer.Simple(1, ForceHGFirstPersonDeath)
	timer.Simple(5, ForceHGFirstPersonDeath)
	timer.Simple(1, ForceHGFont)
	timer.Simple(5, ForceHGFont)
end)

local hg_attachment_draw_distance = CreateClientConVar("hg_attachment_draw_distance", 0, true, nil, "distance to draw attachments", 0, 4096)

xbars = 17
ybars = 30

gradient_l = Material("vgui/gradient-l")

local blur = Material("pp/blurscreen")
local blur2 = Material("effects/shaders/zb_blur" )
local sw, sh = ScrW(), ScrH()

local function MenuUnit(num)
    return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local SOUND_SETTINGS_CLICK = "ui/rem_click.wav"
local SOUND_TYPEWRITER = "shitty/tap-resonant.wav"
local SOUND_TYPEWRITER_LEVEL = 55
local SOUND_TYPEWRITER_VOLUME = 0.25
local SOUND_TYPEWRITER_PITCH = 102

local function PlayTypewriterSound() end

local settings_header_height = 70

local function CreateSettingsFonts()
    local scale = math.min(ScrW(), ScrH()) / 1000

    surface.CreateFont("ZCity_Menu_Small", {
        font = "Arial",
        size = ScreenScale(20),
        weight = 200,
    })
    surface.CreateFont("ZCity_Menu_Tiny", {
        font = "Arial",
        size = ScreenScale(8),
        weight = 200,
    })
    surface.CreateFont("ZCity_Menu_Settings_Medium", {
        font = "Arial",
        size = math.max(16, math.floor(32 * scale)),
        weight = 300,
    })
    surface.CreateFont("ZCity_Menu_Settings_Small", {
        font = "Arial",
        size = math.max(14, math.floor(22 * scale)),
        weight = 300,
    })
    surface.CreateFont("ZCity_Menu_Settings_Tiny", {
        font = "Arial",
        size = math.max(12, math.floor(16 * scale)),
        weight = 300,
    })
    surface.CreateFont("ZCity_Menu_Settings_Category", {
        font = "Arial",
        size = ScreenScale(15),
        weight = 100
    })
end
hook.Add("OnScreenSizeChanged", "ZCity_Settings_Fonts", CreateSettingsFonts)
CreateSettingsFonts()

hg.settings:Sub("Gameplay", "Thoughts & hints")
hg.settings:AddOpt("Gameplay","hg_newthoughts", "New thoughts")
hg.settings:AddOpt("Gameplay","hg_showthoughts", "Show thoughts")
hg.settings:AddOpt("Gameplay","hg_hints", "Show hints")
hg.settings:AddOpt("Gameplay","hg_gary", "HG GARY")
hg.settings:Sub("Gameplay", "Movement")
hg.settings:AddOpt("Gameplay","hg_nojogging", "Disable jogging")
hg.settings:Sub("Gameplay", "Death")
hg.settings:AddOpt("Gameplay","hg_deathfadeout", "Death fade out")
hg.settings:AddOpt("Gameplay","deatheffect_death_screen", "Cinematic death screen")
hg.settings:AddOpt("Gameplay","hg_death_static", "Death static")
hg.settings:AddOpt("Gameplay","hg_death_static_volume", "Death static loudness (%)", false, false, "int")
if not game.IsDedicated() then
	local function SV(convar, title, kind, decimals, range)
		hg.settings:AddOpt("Serverside", convar, title, decimals, nil, kind, range)
	end

	hg.settings:Sub("Serverside", "Survival & body")
	SV("hg_temperaturesystem", "Temperature system", "bool")
	SV("hg_hungersystem", "Hunger system", "bool")
	SV("hg_fallonsideland", "Fall over when landing sideways", "bool")
	SV("hg_bloodimpacts", "Custom blood impact effects", "bool")
	SV("hg_healanims", "Heal & food animations")
	SV("hg_afk_limbs_off", "AFK players lose their limbs", "bool")
	SV("hg_afk_limbs_off_time", "AFK limbs: seconds until it happens", "int", false, {10, 3600})

	hg.settings:Sub("Serverside", "Stamina & movement")
	SV("hg_infstamina", "Infinite stamina", "bool")
	SV("hg_fake_stamina", "Stamina while ragdolled", "bool")
	SV("hg_organism_stamina_sprint_mul", "Sprint stamina drain multiplier", "int", true, {0, 10})
	SV("hg_movement_stamina_debuff", "Movement stamina debuff", "int", true, {0, 1})
	SV("hg_inertiaenabled", "Movement inertia", "bool")
	SV("hg_inertiamul", "Inertia multiplier", "int", true, {0.01, 5})
	SV("hg_movement_speed_gain_mul", "Speed gain multiplier", "int", true, {0.01, 5})
	SV("hg_movement_speed_lose_mul", "Speed loss multiplier", "int", true, {0.01, 5})
	SV("hg_movement_weightmul_mul", "Weight slowdown multiplier", "int", true, {0.01, 5})
	SV("hg_movement_lagcomp", "Movement lag compensation", "bool")
	SV("hg_divejump", "Dive jumps (crouch + jump)", "bool")

	hg.settings:Sub("Serverside", "Ragdolls")
	SV("hg_ragdollcombat", "Ragdoll combat mode")
	SV("hg_euphoria", "Euphoria ragdolls (ragdolls react)", "bool")
	SV("hg_euphoria_strength", "Euphoria strength", "int", true, {0.1, 3})
	SV("hg_euphoria_corpses", "Euphoria on dying / dead bodies", "bool")
	SV("hg_shitty_fake", "Simple fake (ragdoll) mode", "bool")
	SV("hg_no_fake_in_cars", "No fake (ragdoll) in cars", "bool")

	hg.settings:Sub("Serverside", "Vehicles")
	SV("hg_vehicle_freeze", "Freeze items inside vehicles", "bool")
	SV("hg_vehicle_freeze_delay", "Vehicle freeze delay (seconds)", "int", true, {0, 10})
	SV("hg_vehicle_freeze_ragdolls", "Also freeze ragdolls in vehicles", "bool")
	SV("hg_no_camera_in_cars", "No camera in cars", "bool")
	SV("hg_glide_only_closest_seat", "Glide: enter only the closest seat", "bool")
	SV("hg_glide_steering_realism", "Glide: realistic steering", "bool")

	hg.settings:Sub("Serverside", "Camera")
	SV("hg_thirdperson", "Thirdperson (WIP)")
	SV("hg_legacycam", "Legacy camera")
	SV("hg_oldsights", "Old sights (no wobble when aiming)", "bool")

	hg.settings:Sub("Serverside", "Weapons")
	SV("hg_aimtoshoot", "DarkRP-like shoot system (aim to shoot)")
	SV("hg_slings", "Sling system")
	SV("hg_random_atts", "Random attachments on weapon spawn", "bool")
	SV("hg_nomeleestop", "Melee: no stop-on-hit animation", "bool")
	SV("hg_suppression_viewpunch", "Suppression view punch", "bool")
	SV("hg_shoot_tinnitus", "Tinnitus from gunfire", "bool")
	SV("hg_coolhands", "Cool hands on spawn", "bool")

	hg.settings:Sub("Serverside", "NPCs")
	SV("hg_toughnpcs", "Tough npcs")
	SV("hg_noorganismnpcs", "NPCs without organism system", "bool")
	SV("hg_zombtwitching", "Zombies & barnacles twitch", "bool")
	SV("hg_npcspreadmul", "NPC spread multiplier", "int", true, {0, 10})
	SV("hg_npcfireratemul", "NPC burst delay multiplier", "int", true, {0, 10})

	hg.settings:Sub("Serverside", "NPC organism & reactions")
	SV("hg_npc_extended", "Kleiner, Barney, Alyx... get an organism too", "bool")
	SV("hg_npc_behaviour", "NPCs act on their organism (limp, flee, drop weapon)", "bool")
	SV("hg_npc_surrender", "NPCs may surrender", "bool")
	SV("hg_npc_reactions", "NPCs flinch and get pushed when shot", "bool")

	hg.settings:Sub("Serverside", "NPC falling & getting up")
	SV("hg_npc_knockdown", "NPCs fall down as active ragdolls", "bool")
	SV("hg_npcfake_getup", "Downed NPCs get back up", "bool")
	SV("hg_npcfake_down_time", "Least seconds down", "int", true, {0, 30})
	SV("hg_npcfake_getup_time", "Getting up animation (seconds)", "int", true, {0, 5})
	SV("hg_npcfake_death_time", "Dies if it can never get up again (seconds, 0 = never)", "int", true, {0, 300})
	SV("hg_npcfake_euphoria", "Euphoria feel (curl up, hold the wound)", "bool")
	SV("hg_npcfake_wound_hold", "Seconds the hand stays on the wound", "int", true, {0, 60})
	SV("hg_npcfake_cooldown", "Seconds before a hit can knock them down again", "int", true, {0, 60})
	SV("hg_npcfake_bullet_dmg", "Bullet damage that knocks down", "int", true, {0, 50})
	SV("hg_npcfake_bullet_dmg_legs", "Bullet damage that knocks down (legs)", "int", true, {0, 50})
	SV("hg_npcfake_melee_dmg", "Melee damage that knocks down", "int", true, {0, 50})
	SV("hg_npcfake_melee_dmg_legs", "Melee damage that knocks down (legs)", "int", true, {0, 50})
	SV("hg_npcfake_targeting", "Other NPCs shoot at downed NPCs", "bool")
	SV("hg_npcfake_untarget_unconscious", "... but not at unconscious ones", "bool")
	SV("hg_npcfake_target_head", "... and aim at the head", "bool")
	SV("hg_npcfake_writhe", "Writhing strength", "int", true, {0, 5})
	SV("hg_npcfake_flail_rate", "Flailing speed", "int", true, {0, 12})
	SV("hg_npcfake_clamp", "Force limits on downed NPCs", "bool")
	SV("hg_npcfake_max_speed", "Force limit: fastest bone (units/s)", "int", false, {100, 10000})
	SV("hg_npcfake_max_spin", "Force limit: fastest turn (deg/s)", "int", false, {100, 20000})

	hg.settings:Sub("Serverside", "Rounds & server")
	SV("homicide_traitoramount", "Homicide: Traitor Amount", "int")
	SV("hg_sync", "Death sync (kick on death)", "bool")
	SV("hg_norespawn", "Disable respawns", "bool")
	SV("deatheffect_spectator", "Death screen: allow spectating", "bool")
	SV("deatheffect_compat", "Death screen: compatibility mode", "bool")
	SV("deatheffect_options_delay", "Death screen: options delay (seconds)", "int", false, {0, 60})

	hg.settings:Sub("Serverside", "Chat & players")
	SV("hg_furcity", "Furcity")
	SV("hg_appearance_access_for_all", "Appearance full access for all", "bool")
	SV("zchat_maxmessagelength", "Chat: max message length", "int", false, {16, 1024})
	SV("hg_radialinventory", "Radial inventory", "bool")

	hg.settings:Sub("Serverside", "Admin & technical")
	SV("hg_allow_homigrad", "Admin entity drag while spectating", "bool")
	SV("hg_unreliable_nets", "Unreliable nets (optimisation)", "bool")
end

hg.settings:Sub("Debug", "Weapons")
hg.settings:AddOpt("Debug","hg_show_hitposmuzzle", "Show weapon hitpos")
hg.settings:AddOpt("Debug","hg_setzoompos", "Edit weapon zoompos, check console for results")
hg.settings:Sub("Debug", "Hitboxes")
hg.settings:AddOpt("Debug","hg_show_hitbox", "Show hitboxes")

hg.settings:Sub("Optimization", "Performance mode")
hg.settings:AddOpt("Optimization","hg_potatopc", "Potato PC Mode")
hg.settings:AddOpt("Optimization","hg_reduce_screeneffects", "Reduce screen effects 50%")
hg.settings:Sub("Optimization", "Draw distance & update rate")
hg.settings:AddOpt("Optimization","hg_anims_draw_distance", "Animations Draw Distance", true, nil, "int")
hg.settings:AddOpt("Optimization","hg_anim_fps", "Animations FPS", nil, nil, "int")
hg.settings:AddOpt("Optimization","hg_attachment_draw_distance", "Attachment Draw Distance", true, nil, "int")
hg.settings:AddOpt("Optimization","hg_maxsmoketrails", "Maximum Smoke Trails", nil, nil, "int")
hg.settings:AddOpt("Optimization","hg_tpik_distance", "TPIK Render Distance", true, nil, "int")

hg.settings:Sub("Blood", "Performance")
hg.settings:AddOpt("Blood","hg_blood_draw_distance", "Blood Draw Distance")
hg.settings:AddOpt("Blood","hg_blood_fps", "Blood FPS")
hg.settings:AddOpt("Blood","hg_blood_sprites", "Blood Sprites (DISABLED FOR EVERYONE)")
hg.settings:Sub("Blood", "Style")
hg.settings:AddOpt("Blood","hg_old_blood", "Old blood")

hg.settings.tbl["UI"] = hg.settings.tbl["UI"] or {}
hg.settings.tbl["UI"]["hg_font"] = nil
hg.settings:AddOpt("UI","hg_oldradialmenu", "Old Radial Menu")

hg.settings:Sub("Weapons", "Sway & recoil")
hg.settings:AddOpt("Weapons","hg_old_gun_sway", "Old gun sway & recoil")
hg.settings:Sub("Weapons", "Handling")
hg.settings:AddOpt("Weapons","hg_zoomsensitivity", "Scope sensitivity")
hg.settings:AddOpt("Weapons","hg_dynamic_mags", "Dynamic Ammo Inspect")
hg.settings:Sub("Weapons", "Effects & sound")
hg.settings:AddOpt("Weapons","hg_weaponshotblur_enable", "Shooting Blur")
hg.settings:AddOpt("Weapons","hg_highpitchgunfire", "Toggle high pitched gunfire sounds inside buildings")
hg.settings:AddOpt("Weapons","hg_gollavo_headshot_effect", "Gollavo headshot effect")

hg.settings:Sub("View", "Field of view")
hg.settings:AddOpt("View","hg_fov", "Field Of View")
hg.settings:AddOpt("View","hg_nofovzoom", "Disable/Enable FOV Zoom")
hg.settings:Sub("View", "Camera style")
hg.settings:AddOpt("View","hg_realismcam", "Realism camera (shitty)")
hg.settings:AddOpt("View","hg_gopro", "GoPro camera")
hg.settings:AddOpt("View","hg_leancam_mul", "Lean camera mul", true, nil, "int")
hg.settings:Sub("View", "Ragdoll & spectating")
hg.settings:AddOpt("View","hg_cshs_fake", "C'sHS Ragdoll Camera")
hg.settings:AddOpt("View","hg_newfakecam", "New fake camera")
hg.settings:AddOpt("View","hg_newspectate", "Smooth Spectator Camera")
hg.settings:Sub("View", "Admin")
hg.settings:AddOpt("View","hg_gun_cam", "Gun camera (WIP Admin only)")
hg.settings:Sub("Sound", "Music")
hg.settings:AddOpt("Sound","hg_dmusic", "Dynamic Music")
hg.settings:Sub("Sound", "Gunfire")
hg.settings:AddOpt("Sound","hg_quietshots", "Enable/Disable Quietshoot Sounds")


function hg.CreateCategory(ctgName, ParentPanel, yPos)
    local pppanel = vgui.Create('DPanel', ParentPanel)
    pppanel:SetSize(ParentPanel:GetWide() / 1.05, ParentPanel:GetTall() * 0.07)
    pppanel:SetPos(ParentPanel:GetWide() / 2 -pppanel:GetWide() / 2, yPos)
    pppanel.Paint = function(self,w,h)
        surface.SetDrawColor(60,60,60,145)
        surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(42, 42, 42, 184)
		surface.DrawRect(0, h-5, w, 5)
    
        draw.SimpleText(ctgName, 'ZCity_Menu_Settings_Category', w / 2, h / 2, color3, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    
    return pppanel
end

function hg.GetConVarType(convar)
    local stringv = convar:GetString()
    local floatVal = convar:GetFloat()
    local intVal = convar:GetInt()
    local boolVal = convar:GetBool()

    if (stringv == '0' and not boolVal) or (stringv == '1' and boolVal) then
        return 'bool'
    end

    if tonumber(stringv) and math.floor(stringv) == floatVal then
        if intVal == floatVal then
            return "int"
        end
    end

    return "string"
end

local function SetConVarValue(convar, value)
    if not convar then
        return
    end

    local name = convar.GetName and convar:GetName()
    if not name or name == "" then
        return
    end

    if isbool(value) then
        RunConsoleCommand(name, value and "1" or "0")
        return
    end

    RunConsoleCommand(name, tostring(value))
end

local clr_1 = Color(255,255,255,104)
local clr_2 = Color(122,122,122,104)
local clr_3 = Color(28,28,28)
local clr_4 = Color(0, 0, 0, 30)
local clr_5 = Color(30, 29, 29, 30)
local clr_6 = Color(255, 255, 255, 100)
local clr_7 = Color(255, 255, 255, 200)
local clr_8 = Color(205, 205, 210)

local settings_color_blacky = Color(25,25,30,220)
local settings_color_whitey = Color(255,255,255,240)
local settings_color_dim = Color(60,60,60,180)
local settings_color_text = Color(225,225,225)
local settings_color_text_dim = Color(160,160,160)
local settings_color_accent = Color(255,74,43)

local tex_gradient_d = surface.GetTextureID("vgui/gradient-d")
local tex_gradient_r = surface.GetTextureID("vgui/gradient-r")
local tex_gradient_l = surface.GetTextureID("vgui/gradient-l")
local info_row_gradient = Material("vgui/gradient-l")
local settings_menu_gradient_right = Color(18,18,18,65)
local settings_clr_1 = Color(100,100,100,35)
local settings_clr_verygray = Color(10,10,12,235)

local settings_sw, settings_sh = ScrW(), ScrH()
local settings_active_category = nil
local settings_buttons = {}
local settings_category_buttons = {}
local settings_content_panel = nil
local settings_sidebar_panel = nil
local settings_main_panel = nil
local settings_header_label = nil
local isValidMainMenuPanel = false

local info_sections = {
    {title = "Rank", key = "rank"},
    {title = "Leaderboard", key = "leaderboard"},
    {title = "Credits", key = "credits", disabled = true, disabledColor = Color(105, 105, 105, 180)},
    {title = "Socials", key = "socials"}
}
local info_credit_lines = {
    "PLACEHOLDER",
    "PLACEHOLDER",
    "PLACEHOLDER"
}
local info_fallback_band = {
    icon = Material("vgui/mats_jack_awards/10")
}
local info_fallback_medal = {
    icon = Material("vgui/mats_jack_awards/pt")
}
local info_stat_rows = {
    {"Kills", "Kills"},
    {"Headshots", "Headshots"},
    {"Deaths", "Deaths"},
    {"Suicides", "Suicides"}
}
local info_social_links = {
    {
        title = "Lapse",
        subtitle = "In judgement. (Official Community Server)",
        url = DISCORD_URL or "https://discord.gg/Tgz7N58PzV",
        icon = Material("vgui/lapseinjudgement.png", "smooth")
    }
}
local info_social_icon_size = MenuUnit(24)
local info_social_icon_x = MenuUnit(18)
local info_social_text_x = MenuUnit(54)
local info_social_button_w = MenuUnit(72)
local info_social_button_h = MenuUnit(24)
local info_social_button_right = MenuUnit(18)
local info_judge_logo = Material("vgui/judgelogo.png", "noclamp smooth")
local info_judge_url = "https://discord.gg/udJtKDqv4Q"
local info_active_section = nil
local info_section_buttons = {}
local info_content_panel = nil
local info_header_label = nil
local info_header_panel = nil

local function InfoGetObtainedAchievements()
    local results = {}
    if not hg or not hg.achievements or not hg.achievements.achievements_data then return results end
    local created = hg.achievements.achievements_data.created_achevements or {}
    local localach = hg.achievements.GetLocalAchievements and hg.achievements.GetLocalAchievements() or {}

    for key, ach in pairs(created) do
        local playerData = localach and localach[key] or nil
        local value = playerData and playerData.value or ach.start_value or 0
        if value >= (ach.needed_value or 1) then
            results[#results + 1] = ach
        end
    end

    table.sort(results, function(a, b)
        return tostring(a.name or "") < tostring(b.name or "")
    end)

    return results
end

local function InfoHasLocalAchievement(key)
    if not hg or not hg.achievements or not hg.achievements.achievements_data then return false end
    local created = hg.achievements.achievements_data.created_achevements or {}
    local ach = created[key]
    if not ach then return false end
    local localach = hg.achievements.GetLocalAchievements and hg.achievements.GetLocalAchievements() or {}
    local playerData = localach and localach[key] or nil
    return (playerData and playerData.value or ach.start_value or 0) >= (ach.needed_value or 1)
end

local info_stat_methods = {
    Kills = "GetKills",
    Deaths = "GetDeaths",
    Suicides = "GetSuicides"
}

local function InfoGetPlayerStat(ply, key)
    if not IsValid(ply) then return 0 end

    local cached = ply.SvDB and ply.SvDB[key]
    if cached ~= nil then
        return tonumber(cached) or 0
    end

    if key == "Headshots" then
        return tonumber(ply:GetNWInt("Headshots", 0)) or 0
    end

    local methodName = info_stat_methods[key]
    local method = methodName and ply[methodName]
    if isfunction(method) then
        return tonumber(method(ply)) or 0
    end

    return 0
end

local INFO_STORED_STAT_NET = "get_svPData"
local INFO_RANK_NET = "zb_xp_get"

local function InfoCanStartNet(messageName)
    return util.NetworkStringToID(messageName) ~= 0
end

local function InfoRequestStoredStat(ply, key)
    if not IsValid(ply) or not InfoCanStartNet(INFO_STORED_STAT_NET) then return end
    net.Start(INFO_STORED_STAT_NET)
        net.WriteEntity(ply)
        net.WriteString(key)
    net.SendToServer()
end

local function InfoRefreshLocalRankData()
    local ply = LocalPlayer()
    if not IsValid(ply) then return end

    if InfoCanStartNet(INFO_RANK_NET) then
        net.Start(INFO_RANK_NET)
            net.WriteEntity(ply)
        net.SendToServer()
    end

    for _, statData in ipairs(info_stat_rows) do
        InfoRequestStoredStat(ply, statData[2])
    end

    if hg and hg.achievements and hg.achievements.LoadAchievements then
        hg.achievements.LoadAchievements()
    end
end

hook.Add("RoundInfoCalled", "InfoRankRoundRefresh", function()
    timer.Simple(0, function()
        if zb and zb.ROUND_STATE == 3 then
            InfoRefreshLocalRankData()
        end
    end)
end)

hg.Leaderboard = hg.Leaderboard or {Rows = {}, NextRequest = 0}

function hg.Leaderboard.Request(limit)
    if not InfoCanStartNet("zb_sql_leaderboard") then return end
    if (hg.Leaderboard.NextRequest or 0) > CurTime() then return end
    hg.Leaderboard.NextRequest = CurTime() + 3

    net.Start("zb_sql_leaderboard")
        net.WriteUInt(math.Clamp(limit or 10, 1, 10), 8)
    net.SendToServer()
end

function hg.Leaderboard.Get(limit)
    hg.Leaderboard.Request(limit)

    local rows = hg.Leaderboard.Rows or {}
    if limit and #rows > limit then
        local trimmed = {}
        for i = 1, limit do
            trimmed[i] = rows[i]
        end
        return trimmed
    end

    return rows
end

function hg.Leaderboard.GetAwards(row)
    if not row or not zb or not zb.Experience or not zb.Experience.GetAwards then return info_fallback_band, info_fallback_medal end
    return zb.Experience.GetAwards({skill = row.skill or 0, exp = row.xp or 0})
end

if not hg.Leaderboard.NetHooked then
    net.Receive("zb_sql_leaderboard", function()
        local count = net.ReadUInt(8)
        local rows = {}

        for i = 1, count do
            rows[i] = {
                steamid = net.ReadString(),
                name = net.ReadString(),
                skill = net.ReadFloat(),
                xp = net.ReadUInt(32),
                kills = net.ReadUInt(16),
                deaths = net.ReadUInt(16),
                kd = net.ReadFloat()
            }
        end

        hg.Leaderboard.Rows = rows
    end)

    hg.Leaderboard.NetHooked = true
end

-- ---------------------------------------------------------------------------
-- Settings / Keybinds / Information pages (look: see cl_menu_kit.lua)
-- ---------------------------------------------------------------------------
local K = hg.UIKit
local U = K.U
local kc = K.c

local settings_search = ""
local settings_footer = nil
local settings_header = nil

local function SettingsCategoryAllowed(categoryName)
    if (categoryName == "Debug" or categoryName == "Serverside") and not LocalPlayer():IsSuperAdmin() then
        return false
    end
    return true
end

-- the same hidden options as before
local function SettingsOptionAvailable(convarName, settingData)
    if convarName == "hg_gollavo_headshot_effect" and not InfoHasLocalAchievement("gollavo") then return false end
    if convarName == "hg_reduce_screeneffects" then
        local potato = GetConVar("hg_potatopc")
        if not potato or not potato:GetBool() then return false end
    end
    return GetConVar(settingData[2]) ~= nil
end

local function SettingsCountOptions()
    local total = 0
    for categoryName, options in pairs(hg.settings.tbl) do
        if SettingsCategoryAllowed(categoryName) then
            for convarName, settingData in pairs(options) do
                if SettingsOptionAvailable(convarName, settingData) then total = total + 1 end
            end
        end
    end
    return total
end

local function SettingsFirstCategory()
    local names = {}
    for categoryName in pairs(hg.settings.tbl) do
        if SettingsCategoryAllowed(categoryName) then names[#names + 1] = categoryName end
    end
    table.sort(names)
    return names[1]
end

local function SettingsResetActiveCategory()
    local options = hg.settings.tbl[settings_active_category]
    if not options then return end
    for convarName, settingData in pairs(options) do
        local convar = GetConVar(settingData[2])
        if convar and SettingsOptionAvailable(convarName, settingData) then
            RunConsoleCommand(convar:GetName(), convar:GetDefault())
        end
    end
    timer.Simple(0.15, function()
        if IsValid(settings_content_panel) then SettingsRefreshContent() end
    end)
end

-- right-aligned controls of a row, laid out from the right edge
local function RowPlaceRight(row, controls)
    row.PerformLayout = function(self, w, h)
        local x = w - U(6)
        for _, ctrl in ipairs(controls) do
            if IsValid(ctrl) then
                x = x - ctrl:GetWide()
                ctrl:SetPos(x, math.floor((h - ctrl:GetTall()) / 2))
                x = x - U(12)
            end
        end
    end
end

function SettingsRefreshCategoryButtons() end

-- a category's options as a list of {convar, data}: in the order they were added when it has subsections, else A-Z
local function SettingsOrderedOptions(options)
    local list, grouped = {}, false
    for convarName, settingData in pairs(options) do
        list[#list + 1] = {convarName, settingData}
        if settingData[8] then grouped = true end
    end

    if grouped then
        table.sort(list, function(a, b)
            local sa, sb = a[2][9] or 0, b[2][9] or 0
            if sa ~= sb then return sa < sb end
            return (a[2][10] or 0) < (b[2][10] or 0)
        end)
    else
        table.sort(list, function(a, b) return a[1] < b[1] end)
    end

    return list
end

function SettingsRefreshContent()
    if not IsValid(settings_content_panel) then return end
    settings_content_panel:Clear()

    if not settings_active_category or not hg.settings.tbl[settings_active_category] then
        settings_active_category = SettingsFirstCategory()
    end
    if IsValid(settings_header) then settings_header:SetTitle(settings_active_category or "Settings") end

    local scroll = vgui.Create("DScrollPanel", settings_content_panel)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    local searching = settings_search ~= ""
    local categories = {}
    if searching then
        for categoryName in pairs(hg.settings.tbl) do
            if SettingsCategoryAllowed(categoryName) then categories[#categories + 1] = categoryName end
        end
        table.sort(categories)
    else
        categories[1] = settings_active_category
    end

    local shown = 0
    for _, categoryName in ipairs(categories) do
        local options = hg.settings.tbl[categoryName] or {}
        local lastHeader = nil

        for _, entryData in ipairs(SettingsOrderedOptions(options)) do
            local convarName, settingData = entryData[1], entryData[2]
            if not SettingsOptionAvailable(convarName, settingData) then continue end
            local convar = GetConVar(settingData[2])

            if searching then
                local hay = string.lower(settingData[3] .. " " .. settingData[2])
                if not string.find(hay, settings_search, 1, true) then continue end
            end

            -- header: the subsection's name (while searching, category / subsection so the results stay readable)
            local sub = settingData[8]
            local header = searching and (sub and (categoryName .. " / " .. sub) or categoryName) or sub
            if header and header ~= lastHeader then
                K.Section(scroll, header)
            end
            lastHeader = header

            shown = shown + 1
            local convarType = settingData[6] or hg.GetConVarType(convar)
            local help = convar:GetHelpText() or ""
            local row = K.Row(scroll, settingData[3], help, U(78))
            local controls = {}

            if convarType == "bool" then
                local toggle = K.Toggle(row,
                    function() return convar:GetBool() end,
                    function(value) RunConsoleCommand(convar:GetName(), value and "1" or "0") end)
                controls[#controls + 1] = toggle

            elseif convarType == "int" then
                row.TextFrac = 0.4
                local decimals = settingData[4] and 2 or 0
                -- replicated convars don't carry their min/max to the client, so an option can give its own range
                local range = settingData[7]
                local min = range and range[1] or convar:GetMin() or 0
                local max = range and range[2] or convar:GetMax() or 100
                local function current() return decimals > 0 and convar:GetFloat() or convar:GetInt() end

                local entry = vgui.Create("DTextEntry", row)
                entry:SetSize(U(78), U(32))
                K.SkinEntry(entry)
                entry:SetNumeric(true)
                entry:SetText(tostring(current()))
                local lastShown = current()
                function entry:OnEnter()
                    local value = tonumber(self:GetValue())
                    if value then RunConsoleCommand(convar:GetName(), tostring(math.Round(value, decimals))) end
                end
                function entry:OnLoseFocus()
                    self:OnEnter()
                    lastShown = nil   -- show the real value again (it may have been clamped)
                    hook.Call("OnTextEntryLoseFocus", nil, self)
                end
                local oldThink = entry.Think
                function entry:Think()
                    if oldThink then oldThink(self) end
                    if not self:HasFocus() then
                        -- only touch the text when the value actually changed (this runs every frame for every number row)
                        local value = current()
                        if value ~= lastShown then
                            lastShown = value
                            local text = tostring(value)
                            if self:GetText() ~= text then self:SetText(text) end
                        end
                    end
                end

                local slider = K.Slider(row, U(220),
                    function() return math.Clamp((current() - min) / math.max(0.0001, max - min), 0, 1) end,
                    function(frac)
                        RunConsoleCommand(convar:GetName(), tostring(math.Round(min + frac * (max - min), decimals)))
                    end)
                -- the number is in the box next to the slider
                controls[#controls + 1] = entry
                controls[#controls + 1] = slider

            elseif convarType == "string" then
                local entry = vgui.Create("DTextEntry", row)
                entry:SetSize(U(240), U(32))
                K.SkinEntry(entry)
                entry:SetText(convar:GetString())
                entry:SetUpdateOnType(true)
                function entry:OnValueChange(value)
                    RunConsoleCommand(convar:GetName(), value)
                end
                controls[#controls + 1] = entry
            end

            RowPlaceRight(row, controls)
        end
    end

    if shown == 0 then
        local empty = vgui.Create("DPanel", scroll)
        empty:Dock(TOP)
        empty:SetTall(U(60))
        empty.Paint = function(self, w, h)
            K.Text("NO SETTINGS FOUND", "ZC_K_Kicker", U(4), h / 2, kc.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    if IsValid(settings_footer) then
        settings_footer.Left = shown .. " of " .. SettingsCountOptions() .. " settings shown"
    end
end

function hg.DrawSettings(ParentPanel)
    settings_sw, settings_sh = ParentPanel:GetWide(), ParentPanel:GetTall()
    isValidMainMenuPanel = IsValid(ParentPanel)
    K.FadeIn(ParentPanel)
    ParentPanel.Paint = function() end

    settings_search = ""
    if not settings_active_category or not hg.settings.tbl[settings_active_category] or not SettingsCategoryAllowed(settings_active_category) then
        settings_active_category = SettingsFirstCategory()
    end

    local header = K.Header(ParentPanel, "Settings", settings_active_category or "Settings")
    settings_header = header
    header:AddButton("Reset", function() SettingsResetActiveCategory() end)

    local footer = K.Footer(ParentPanel, "", "Changes apply instantly")
    settings_footer = footer

    local items = {}
    local names = {}
    for categoryName in pairs(hg.settings.tbl) do
        if SettingsCategoryAllowed(categoryName) then names[#names + 1] = categoryName end
    end
    table.sort(names)
    for _, categoryName in ipairs(names) do
        items[#items + 1] = {key = categoryName, title = categoryName}
    end

    K.NavList(ParentPanel, items,
        function() return settings_active_category end,
        function(key)
            settings_active_category = key
            SettingsRefreshContent()
        end, U(250))

    local right = vgui.Create("DPanel", ParentPanel)
    right:Dock(FILL)
    right:DockMargin(0, U(20), 0, 0)
    right.Paint = function() end

    local search = vgui.Create("DTextEntry", right)
    search:Dock(TOP)
    search:SetTall(U(44))
    K.SkinEntry(search, "Search settings...")
    search:SetUpdateOnType(true)
    function search:OnValueChange(value)
        settings_search = string.lower(string.Trim(value or ""))
        SettingsRefreshContent()
    end

    local holder = vgui.Create("DPanel", right)
    holder:Dock(FILL)
    holder:DockMargin(0, U(6), 0, 0)
    holder.Paint = function() end
    settings_content_panel = holder

    SettingsRefreshContent()
end

-- ---------------------------------------------------------------------------
-- Keybinds
-- ---------------------------------------------------------------------------
local keybinds_content_panel = nil

local function KeybindsFormatKey(key)
    if not key or key == KEY_NONE or key == -999 then return "NONE" end
    local keyName = input.GetKeyName(key)
    return keyName and string.upper(keyName) or tostring(key)
end

local function KeybindsSetBind(bindName, slot, key)
    hg.Binds.CurrentBinds[bindName] = hg.Binds.CurrentBinds[bindName] or {KEY_NONE, nil}
    hg.Binds.CurrentBinds[bindName][slot] = key == KEY_NONE and nil or key
    hg.Binds.SaveThem()
end

local function KeybindsResetDefaults()
    for bindName, keys in pairs(hg.Binds.StandartBinds or {}) do
        hg.Binds.CurrentBinds[bindName] = {keys[1], keys[2]}
    end
    hg.Binds.SaveThem()
end

local function KeybindsCreateBinder(parent, bindName, slot)
    local binder = vgui.Create("DBinder", parent)
    binder:SetSize(U(130), U(32))
    binder:SetValue((hg.Binds.CurrentBinds[bindName] or {})[slot] or KEY_NONE)
    binder:SetFont("ZC_K_Small")

    function binder:Paint(w, h)
        surface.SetDrawColor(14, 14, 16, 240)
        surface.DrawRect(0, 0, w, h)
        K.Outline(0, 0, w, h, self:IsHovered() and Color(255, 74, 43, 200) or Color(255, 255, 255, 60))
        K.Text(self.Trapping and "PRESS A BUTTON" or KeybindsFormatKey(self:GetValue()), "ZC_K_Btn", w / 2, h / 2, kc.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return true
    end

    function binder:OnChange(key)
        KeybindsSetBind(bindName, slot, key)
    end

    return binder
end

function KeybindsRefreshContent()
    if not IsValid(keybinds_content_panel) then return end
    keybinds_content_panel:Clear()

    local scroll = vgui.Create("DScrollPanel", keybinds_content_panel)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    for bindName in SortedPairs(hg.Binds.CurrentBinds or {}) do
        local row = K.Row(scroll, hg.Binds.Names[bindName] or bindName, bindName, U(76))

        local clear = K.Button(row, "Clear", function()
            hg.Binds.CurrentBinds[bindName] = {KEY_NONE, nil}
            hg.Binds.SaveThem()
            KeybindsRefreshContent()
        end)
        local binder1 = KeybindsCreateBinder(row, bindName, 1)
        local binder2 = KeybindsCreateBinder(row, bindName, 2)
        RowPlaceRight(row, {binder2, binder1, clear})
    end
end

function hg.DrawKeybinds(ParentPanel)
    settings_sw, settings_sh = ParentPanel:GetWide(), ParentPanel:GetTall()
    K.FadeIn(ParentPanel)
    ParentPanel.Paint = function() end

    local header = K.Header(ParentPanel, "Controls", "Keybinds")
    header:AddButton("Reset defaults", function()
        KeybindsResetDefaults()
        KeybindsRefreshContent()
    end)

    K.Footer(ParentPanel, "Binds made in the console still work alongside these", "Changes are saved automatically")

    local holder = vgui.Create("DPanel", ParentPanel)
    holder:Dock(FILL)
    holder:DockMargin(0, U(16), 0, 0)
    holder.Paint = function() end
    keybinds_content_panel = holder

    KeybindsRefreshContent()
end

-- ---------------------------------------------------------------------------
-- Information
-- ---------------------------------------------------------------------------
local XP_PER_LEVEL = 1000

local function InfoActiveTitle()
    for _, data in ipairs(info_sections) do
        if data.key == info_active_section then return data.title end
    end
    return "Rank"
end

local function InfoPlayerName(ply)
    local name = ply:GetNWString("PlayerName", "")
    if name == "" then name = ply:Nick() end
    return name
end

local function InfoDrawMedal(x, y, size, band, medal)
    if band and band.icon then
        surface.SetMaterial(band.icon)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawTexturedRect(x, y, size, size)
    end
    if medal and medal.icon then
        surface.SetMaterial(medal.icon)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawTexturedRect(x, y, size, size)
    end
end

local function InfoLocalAwards()
    local ply = LocalPlayer()
    local band, medal = info_fallback_band, info_fallback_medal
    if IsValid(ply) and ply.GetAwards then
        band, medal = ply:GetAwards()
    end
    return band or info_fallback_band, medal or info_fallback_medal
end

local function InfoBuildRank(content)
    InfoRefreshLocalRankData()

    local scroll = vgui.Create("DScrollPanel", content)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    -- profile card
    local profile = vgui.Create("DPanel", scroll)
    profile:Dock(TOP)
    profile:SetTall(U(132))
    profile:DockMargin(0, 0, U(14), U(14))
    profile.Paint = function(self, w, h)
        K.DrawCard(0, 0, w, h, true)
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        local band, medal = InfoLocalAwards()
        InfoDrawMedal(U(24), U(18), U(96), band, medal)

        local exp = math.floor(tonumber(ply.exp) or 0)
        local level = math.floor(exp / XP_PER_LEVEL) + 1
        local into = exp % XP_PER_LEVEL
        local x = U(144)
        K.Text(K.Fit(InfoPlayerName(ply), "ZC_K_Mid", w - x - U(20)), "ZC_K_Mid", x, U(18), kc.text)
        K.Text(string.upper("Rank  ·  " .. ((medal and medal.name) or "Unranked")), "ZC_K_Kicker", x, U(56), kc.dim)

        local barX, barW = x, w - x - U(24)
        K.Text("LEVEL " .. level, "ZC_K_Kicker", barX, U(82), kc.text)
        K.Text(into .. " / " .. XP_PER_LEVEL .. " XP", "ZC_K_Kicker", barX + barW, U(82), kc.label, TEXT_ALIGN_RIGHT)
        K.Box(barX, U(102), barW, U(6), Color(255, 255, 255, 36))
        K.Box(barX, U(102), math.floor(barW * into / XP_PER_LEVEL), U(6), kc.accent)
    end

    -- stat cards
    local stats = vgui.Create("DPanel", scroll)
    stats:Dock(TOP)
    stats:SetTall(U(112))
    stats:DockMargin(0, 0, U(14), U(18))
    local statCache, nextStat = {}, 0
    stats.Paint = function(self, w, h)
        local ply = LocalPlayer()
        if CurTime() >= nextStat and IsValid(ply) then
            nextStat = CurTime() + 0.5
            for _, row in ipairs(info_stat_rows) do
                statCache[row[2]] = math.floor(InfoGetPlayerStat(ply, row[2]))
            end
        end
        local kills, heads = statCache.Kills or 0, statCache.Headshots or 0
        local deaths, suicides = statCache.Deaths or 0, statCache.Suicides or 0
        local kd = kills / math.max(math.max(deaths - suicides, 0), 1)
        local subs = {
            Kills = "ALL TIME",
            Headshots = (kills > 0 and math.floor(heads / kills * 100) or 0) .. "% OF KILLS",
            Deaths = string.format("K/D %.2f", kd),
            Suicides = "",
        }
        local gap = U(12)
        local cw = math.floor((w - gap * 3) / 4)
        for i, row in ipairs(info_stat_rows) do
            local x = (i - 1) * (cw + gap)
            K.DrawCard(x, 0, cw, h, false)
            K.Text(string.upper(row[1]), "ZC_K_Kicker", x + U(16), U(14), kc.label)
            K.Text(tostring(statCache[row[2]] or 0), "ZC_K_Big", x + U(16), U(34), kc.text)
            K.Text(subs[row[2]] or "", "ZC_K_Kicker", x + U(16), h - U(22), kc.dim)
        end
    end

    -- achievements
    local achHeader = vgui.Create("DPanel", scroll)
    achHeader:Dock(TOP)
    achHeader:SetTall(U(34))
    local achTotal = 0
    achHeader.Paint = function(self, w, h)
        local created = hg.achievements and hg.achievements.achievements_data and hg.achievements.achievements_data.created_achevements
        achTotal = created and table.Count(created) or 0
        local text = "ACHIEVEMENTS  ·  " .. #InfoGetObtainedAchievements() .. (achTotal > 0 and (" / " .. achTotal) or "")
        K.Text(text, "ZC_K_Kicker", U(2), h - U(8), kc.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end

    local chips = vgui.Create("DPanel", scroll)
    chips:Dock(TOP)
    chips:SetTall(U(96))
    chips:DockMargin(0, 0, U(14), U(10))
    local obtained, nextAch = {}, 0
    chips.Paint = function(self, w, h)
        if CurTime() >= nextAch then
            nextAch = CurTime() + 1
            obtained = InfoGetObtainedAchievements()
        end
        if #obtained == 0 then
            K.Text("NO ACHIEVEMENTS OBTAINED YET", "ZC_K_Kicker", U(4), U(20), kc.dim)
            return
        end
        local x, y, rowH = 0, 0, U(40)
        for i, ach in ipairs(obtained) do
            local label = string.upper(ach.name or "ACHIEVEMENT")
            surface.SetFont("ZC_K_Btn")
            local tw = surface.GetTextSize(label)
            local cw = tw + U(40)
            if x + cw > w then
                x, y = 0, y + rowH + U(8)
                if y + rowH > h then
                    K.Text("+" .. (#obtained - i + 1) .. " MORE", "ZC_K_Kicker", U(4), y + U(12), kc.dim)
                    break
                end
            end
            surface.SetDrawColor(kc.card)
            K.Slanted(x, y, cw, rowH, U(8))
            K.Text(label, "ZC_K_Btn", x + cw / 2 - U(4), y + rowH / 2, kc.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            x = x + cw + U(10)
        end
    end

    -- leaderboard preview
    local lbHeader = vgui.Create("DPanel", scroll)
    lbHeader:Dock(TOP)
    lbHeader:SetTall(U(34))
    lbHeader.Paint = function(self, w, h)
        K.Text("LEADERBOARD  ·  TOP 3", "ZC_K_Kicker", U(2), h - U(8), kc.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end

    local board = vgui.Create("DPanel", scroll)
    board:Dock(TOP)
    board:SetTall(U(132))
    board:DockMargin(0, 0, U(14), 0)
    local leaders, nextLeaders = {}, 0
    board.Paint = function(self, w, h)
        if CurTime() >= nextLeaders then
            nextLeaders = CurTime() + 2
            leaders = hg.Leaderboard.Get(3)
        end
        if #leaders == 0 then
            K.Text("NO LEADERBOARD DATA", "ZC_K_Kicker", U(4), U(20), kc.dim)
            return
        end
        local myId = IsValid(LocalPlayer()) and LocalPlayer():SteamID64() or ""
        for i, row in ipairs(leaders) do
            local y = (i - 1) * U(42)
            local mine = row.steamid == myId
            if mine then
                K.Box(0, y, w, U(40), Color(255, 255, 255, 26))
                K.Box(0, y, U(3), U(40), kc.accent)
            end
            K.Text(string.format("%02d", i), "ZC_K_Small", U(14), y + U(20), kc.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Text(K.Fit(row.name, "ZC_K_Text", w - U(220)), "ZC_K_Text", U(56), y + U(20), kc.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Text(tostring(row.xp) .. " XP", "ZC_K_Text", w - U(10), y + U(20), kc.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            K.Box(0, y + U(41), w, 1, Color(255, 255, 255, 22))
        end
    end
end

local function InfoBuildLeaderboard(content)
    local scroll = vgui.Create("DScrollPanel", content)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    local rows = {}
    local lastRefresh = 0

    local function Rebuild()
        for _, row in ipairs(rows) do
            if IsValid(row) then row:Remove() end
        end
        rows = {}

        local leaders = hg.Leaderboard.Get(10)
        if #leaders == 0 then
            local empty = vgui.Create("DPanel", scroll)
            empty:Dock(TOP)
            empty:SetTall(U(60))
            empty.Paint = function(self, w, h)
                K.Text("NO LEADERBOARD DATA", "ZC_K_Kicker", U(4), h / 2, kc.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            rows[#rows + 1] = empty
            return
        end

        for rank, data in ipairs(leaders) do
            local row = vgui.Create("DPanel", scroll)
            row:Dock(TOP)
            row:DockMargin(0, 0, U(14), U(8))
            row:SetTall(U(64))
            row.Hover = 0
            row.Paint = function(self, w, h)
                self.Hover = LerpFT(0.2, self.Hover, self:IsHovered() and 1 or 0)
                surface.SetDrawColor(30 + 16 * self.Hover, 30 + 16 * self.Hover, 33 + 16 * self.Hover, 235)
                surface.DrawRect(0, 0, w, h)
                if rank <= 3 then K.Box(0, 0, U(3), h, kc.accent) end
                K.Text(string.format("%02d", rank), "ZC_K_Small", U(18), h / 2, kc.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                K.Text(K.Fit(data.name, "ZC_K_Text", w - U(420)), "ZC_K_Text", U(116), U(22), kc.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                K.Text(string.format("K/D %.2f", data.kd), "ZC_K_Kicker", U(116), U(45), kc.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                K.Text("XP " .. data.xp, "ZC_K_Text", w - U(70), U(22), kc.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                K.Text("K " .. math.floor(data.kills) .. "   D " .. math.floor(data.deaths), "ZC_K_Kicker", w - U(70), U(45), kc.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                local band, med = hg.Leaderboard.GetAwards(data)
                InfoDrawMedal(w - U(54), U(14), U(36), band or info_fallback_band, med or info_fallback_medal)
            end

            local avatar = vgui.Create("AvatarImage", row)
            avatar:SetSize(U(40), U(40))
            avatar:SetPos(U(56), U(12))
            avatar:SetMouseInputEnabled(false)
            avatar:SetSteamID(data.steamid, 64)
            avatar.PaintOver = function(self, w, h)
                K.Outline(0, 0, w, h, Color(255, 255, 255, 50))
            end

            rows[#rows + 1] = row
        end
    end

    scroll.Think = function()
        if lastRefresh > CurTime() then return end
        lastRefresh = CurTime() + 2
        Rebuild()
    end
    Rebuild()
end

local function InfoBuildCredits(content)
    local scroll = vgui.Create("DScrollPanel", content)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    for _, line in ipairs(info_credit_lines) do
        local row = vgui.Create("DPanel", scroll)
        row:Dock(TOP)
        row:DockMargin(0, 0, U(14), U(8))
        row:SetTall(U(60))
        row.Paint = function(self, w, h)
            K.DrawCard(0, 0, w, h, false)
            K.Text(line, "ZC_K_Text", U(18), h / 2, kc.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end
end

local function InfoBuildSocials(content)
    local holder = vgui.Create("DPanel", content)
    holder:Dock(FILL)
    holder.Paint = function() end

    local bottomLogo = vgui.Create("DPanel", holder)
    bottomLogo:Dock(BOTTOM)
    bottomLogo:SetTall(U(250))
    bottomLogo.Paint = function(self, w, h)
        K.Text("ALSO CHECK OUT", "ZC_K_Kicker", w / 2, U(10), kc.label, TEXT_ALIGN_CENTER)
    end

    local judgeButton = vgui.Create("DButton", bottomLogo)
    judgeButton:SetText("")
    judgeButton:SetCursor("hand")
    judgeButton.Hover = 0
    judgeButton.DoClick = function() gui.OpenURL(info_judge_url) end
    judgeButton.Think = function(self)
        self.Hover = LerpFT(0.12, self.Hover, self:IsHovered() and 1 or 0)
    end
    judgeButton.Paint = function(self, w, h)
        local scale = 1 + self.Hover * 0.06
        local aspect = math.max(1, info_judge_logo:Height()) / math.max(1, info_judge_logo:Width())
        local baseW = math.min(w / 1.06, (h / 1.06) / aspect)
        local drawW, drawH = baseW * scale, baseW * aspect * scale
        surface.SetMaterial(info_judge_logo)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawTexturedRect(math.floor(w / 2 - drawW / 2), math.floor(h / 2 - drawH / 2), drawW, drawH)
    end
    bottomLogo.PerformLayout = function(self, w, h)
        local areaH = h - U(36)
        local aspect = math.max(1, info_judge_logo:Height()) / math.max(1, info_judge_logo:Width())
        local bw = math.min(w - U(20), U(380))
        local bh = math.min(areaH - U(10), U(200), bw * aspect)
        bw = bh / aspect
        judgeButton:SetSize(math.ceil(bw * 1.06), math.ceil(bh * 1.06))
        judgeButton:SetPos(math.floor(w / 2 - judgeButton:GetWide() / 2), U(36) + math.floor(areaH / 2 - judgeButton:GetTall() / 2))
    end

    local scroll = vgui.Create("DScrollPanel", holder)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    for _, social in ipairs(info_social_links) do
        local row = vgui.Create("DButton", scroll)
        row:Dock(TOP)
        row:DockMargin(0, 0, U(14), U(8))
        row:SetTall(U(72))
        row:SetText("")
        row:SetCursor("hand")
        row.Hover = 0
        row.DoClick = function()
            if social.url and social.url ~= "" then gui.OpenURL(social.url) end
        end
        row.Think = function(self)
            self.Hover = LerpFT(0.2, self.Hover, self:IsHovered() and 1 or 0)
        end
        row.Paint = function(self, w, h)
            local v = 30 + 16 * self.Hover
            surface.SetDrawColor(v, v, v + 3, 235)
            surface.DrawRect(0, 0, w, h)
            K.Box(0, 0, U(3), h, Color(255, 74, 43, 110 + 145 * self.Hover))
            if social.icon then
                surface.SetMaterial(social.icon)
                surface.SetDrawColor(255, 255, 255, 230)
                surface.DrawTexturedRect(U(22), h / 2 - U(18), U(36), U(36))
            end
            K.Text(social.title, "ZC_K_Text", U(80), U(22), kc.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Text(social.subtitle, "ZC_K_Small", U(80), U(48), kc.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            local bw, bh = U(84), U(34)
            local bx, by = w - bw - U(20), h / 2 - bh / 2
            surface.SetDrawColor(14, 14, 16, 245)
            K.Slanted(bx, by, bw, bh, U(6))
            K.Outline(bx, by, bw - U(6), bh, Color(255, Lerp(self.Hover, 255, 74), Lerp(self.Hover, 255, 43), 120 + 100 * self.Hover))
            K.Text("JOIN", "ZC_K_Btn", bx + bw / 2 - U(3), by + bh / 2, kc.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end

function InfoRefreshContent()
    if not IsValid(info_content_panel) then return end
    info_content_panel:Clear()

    local sectionKey = info_active_section or "rank"
    for _, data in ipairs(info_sections) do
        if data.key == sectionKey and data.disabled then
            sectionKey = "rank"
            info_active_section = "rank"
            break
        end
    end

    if IsValid(info_header_panel) then info_header_panel:SetTitle(InfoActiveTitle()) end

    if sectionKey == "rank" then InfoBuildRank(info_content_panel)
    elseif sectionKey == "leaderboard" then InfoBuildLeaderboard(info_content_panel)
    elseif sectionKey == "credits" then InfoBuildCredits(info_content_panel)
    elseif sectionKey == "socials" then InfoBuildSocials(info_content_panel) end
end

function hg.DrawInformation(ParentPanel)
    settings_sw, settings_sh = ParentPanel:GetWide(), ParentPanel:GetTall()
    K.FadeIn(ParentPanel)
    ParentPanel.Paint = function() end

    if not info_active_section then
        info_active_section = info_sections[1] and info_sections[1].key or "rank"
    end

    local header = K.Header(ParentPanel, "Information", InfoActiveTitle())
    info_header_panel = header

    K.Footer(ParentPanel, "Stats are kept across rounds", "Socials: Lapse · In Judgement")

    local items = {}
    for _, data in ipairs(info_sections) do
        items[#items + 1] = {key = data.key, title = data.title, disabled = data.disabled}
    end
    K.NavList(ParentPanel, items,
        function() return info_active_section end,
        function(key)
            info_active_section = key
            InfoRefreshContent()
        end, U(250))

    local holder = vgui.Create("DPanel", ParentPanel)
    holder:Dock(FILL)
    holder:DockMargin(0, U(20), 0, U(10))
    holder.Paint = function() end
    info_content_panel = holder

    InfoRefreshContent()
end

-- Kept under their own names so another copy of these menus loading later cannot replace them
hg.StaticMenu = hg.StaticMenu or {}
hg.StaticMenu.DrawSettings = hg.DrawSettings
hg.StaticMenu.DrawKeybinds = hg.DrawKeybinds
hg.StaticMenu.DrawInformation = hg.DrawInformation
