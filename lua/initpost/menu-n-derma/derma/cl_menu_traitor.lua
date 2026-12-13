if not hg then return end

local function MenuUnit(num)
    return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local TRAITOR_MENU_FONT = "ZCity_Traitor_Loadout"
local TRAITOR_POINTS_FONT = "ZCity_Traitor_Points"
local TRAITOR_PRESET_BUTTON_HEIGHT = 34
local TRAITOR_LIST_BUTTON_HEIGHT = 38
local TRAITOR_ADDON_BUTTON_HEIGHT = 32
local TRAITOR_BUTTON_SPACING = 4
local TRAITOR_LIST_WIDTH = 0.6
local TRAITOR_HEADER_HEIGHT = 70
local TRAITOR_LIST_SLIDE_SPEED = 10
local TRAITOR_PREVIEW_SLIDE_SPEED = 10
local TRAITOR_CONTENT_FADE_SPEED = 12
local TRAITOR_LIST_START_OFFSET = 80
local TRAITOR_PREVIEW_START_OFFSET = 80

local function CreateTraitorMenuFonts()
    surface.CreateFont(TRAITOR_MENU_FONT, {
        font = "Arial",
        size = ScreenScale(10),
        weight = 400,
        antialias = true
    })

    surface.CreateFont(TRAITOR_POINTS_FONT, {
        font = "Arial",
        size = ScreenScale(12),
        weight = 400,
        antialias = true
    })
end

hook.Add("OnScreenSizeChanged", "ZCity_TraitorLoadout_Fonts", CreateTraitorMenuFonts)
CreateTraitorMenuFonts()

local color_whitey = Color(225, 225, 225, 255)
local clr_verygray = Color(10, 10, 19, 235)
local menu_gradient_right = Color(18, 18, 18, 65)
local clr_1 = Color(100, 100, 100, 35)

local tex_gradient_r = Material("vgui/gradient-r")
local tex_gradient_l = Material("vgui/gradient-l")
local tex_gradient_d = Material("vgui/gradient-d")

local SOUND_TYPEWRITER = "shitty/tap-resonant.wav"
local SOUND_TYPEWRITER_LEVEL = 55
local SOUND_TYPEWRITER_VOLUME = 0.25
local SOUND_TYPEWRITER_PITCH = 102
local SOUND_SETTINGS_CLICK = "ui/rem_click.wav"
local SOUND_MENU_SELECT = "ui/rem_select.wav"

local function PlayTypewriterSound() end

local function SetupAnimatedLabel(lbl, text, delay, charSpeed)
    lbl:SetText(string.rep("#", #text))
    lbl:SetMouseInputEnabled(true)
    lbl:SizeToContents()
    lbl.OpenTime = CurTime() + (delay or 0)
    lbl.HoverLerp = 0
    lbl.LineLerp = 0
    lbl.HoverScale = 0.008
    lbl.LabelText = text
    lbl.CharSpeed = charSpeed or 15
end

local function ThinkAnimatedLabel(self)
    local isHovered = self:IsHovered()
    self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, isHovered and 1 or 0)
    self.LineLerp = LerpFT(0.2, self.LineLerp or 0, isHovered and 1 or 0)

    local elapsed = CurTime() - (self.OpenTime or CurTime())
    local charsToShow = math.floor(math.max(elapsed, 0) * (self.CharSpeed or 15))
    local target = self.LabelText or ""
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

local function PaintAnimatedLabel(self, w, h)
    local isHovered = self:IsHovered()
    local flash = isHovered and (0.5 + 0.5 * math.sin(CurTime() * 10)) or 0
    local textColor = color_whitey
    local outlineColor = Color(0, 0, 0, 255)

    if isHovered then
        local v = 175 + flash * 80
        textColor = Color(v, v, v, 255)
        local inv = 255 - v
        outlineColor = Color(inv, inv, inv, 255)
    end

    surface.SetFont(self:GetFont())
    local tw, th = surface.GetTextSize(self:GetText())
    local scale = 1 + (self.HoverLerp or 0) * (self.HoverScale or 0.02)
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

CreateClientConVar("hmcd_traitor_loadout", "", true, true, "Saved traitor loadout")
CreateClientConVar("hmcd_hero_loadout", "", true, true, "Saved hero loadout")
CreateClientConVar("hmcd_weapon_skins", "", true, true, "Saved weapon skins")

local RoleConfigs = {
    traitor = {
        title = "TRAITOR",
        buttonTitle = "Traitor",
        maxPoints = 30,
        convar = "hmcd_traitor_loadout",
        saveFile = "zcity_traitor_loadout.txt",
        presetFile = "zcity_traitor_presets.txt",
        skillsets = {
            ["none"] = {cost = 0, name = "None", desc = "You spent time collecting supplies and weapons instead of building a real specialty."},
            ["infiltrator"] = {cost = 15, name = "Infiltrator", desc = "Break necks and disguise as victims."},
            ["assassin"] = {cost = 15, name = "Assassin", desc = "Better gun control and more endurance."},
            ["damned"] = {cost = 30, name = "Damned", desc = "You start with nothing."},
            ["chemist"] = {cost = 10, name = "Chemist", desc = "Detect chemicals in the air."}
        },
        items = {
            ["weapon_p22"] = {cost = 6, name = "Walther P22"},
            ["weapon_taser"] = {cost = 6, name = "Taser"},
            ["weapon_buck200knife"] = {cost = 2, name = "Buck 200 Knife"},
            ["weapon_sogknife"] = {cost = 2, name = "SOG Knife"},
            ["weapon_hg_rgd_tpik"] = {cost = 4, name = "RGD-5 Grenade"},
            ["weapon_adrenaline"] = {cost = 3, name = "Epipen"},
            ["weapon_hg_shuriken"] = {cost = 1, name = "Shuriken"},
            ["weapon_hg_smokenade_tpik"] = {cost = 2, name = "Smoke Grenade"},
            ["weapon_traitor_ied"] = {cost = 5, name = "IED"},
            ["weapon_traitor_poison1"] = {cost = 2, name = "Tetrodotoxin Syringe"},
            ["weapon_traitor_poison2"] = {cost = 2, name = "VX vial"},
            ["weapon_traitor_poison3"] = {cost = 4, name = "Cyanide Canister"},
            ["weapon_traitor_poison4"] = {cost = 2, name = "Curare vial"},
            ["weapon_traitor_poison_consumable"] = {cost = 3, name = "Potassium Cyanide Powder"},
            ["weapon_traitor_suit"] = {cost = 1, name = "Traitor Suit"},
            ["weapon_hg_jam"] = {cost = 1, name = "Door Jam"},
            ["weapon_walkie_talkie"] = {cost = 1, name = "Walkie-Talkie"}
        },
        addons = {
            ["weapon_p22_silencer"] = {cost = 2, name = "P22 Silencer", parent = "weapon_p22"},
            ["weapon_p22_ammo"] = {cost = 2, name = "P22 Extra Ammo", parent = "weapon_p22", desc = "Start with an extra magazine."}
        },
        addonOrder = {
            ["weapon_p22"] = {"weapon_p22_silencer", "weapon_p22_ammo"}
        },
        exclusions = {
            ["weapon_buck200knife"] = {["weapon_sogknife"] = true},
            ["weapon_sogknife"] = {["weapon_buck200knife"] = true}
        },
        defaultPresets = {
            {
                name = "Legacy",
                loadout = {
                    skillset = "none",
                    weapons = {
                        "weapon_p22",
                        "weapon_p22_silencer",
                        "weapon_buck200knife",
                        "weapon_hg_rgd_tpik",
                        "weapon_adrenaline",
                        "weapon_hg_shuriken",
                        "weapon_hg_smokenade_tpik",
                        "weapon_traitor_ied",
                        "weapon_traitor_poison1",
                        "weapon_traitor_suit",
                        "weapon_hg_jam",
                        "weapon_walkie_talkie"
                    }
                }
            },
            {
                name = "Infiltrator",
                loadout = {
                    skillset = "infiltrator",
                    weapons = {
                        "weapon_sogknife",
                        "weapon_adrenaline",
                        "weapon_hg_smokenade_tpik"
                    }
                }
            },
            {
                name = "Assassin",
                loadout = {
                    skillset = "assassin",
                    weapons = {
                        "weapon_p22",
                        "weapon_p22_silencer",
                        "weapon_sogknife",
                        "weapon_adrenaline"
                    }
                }
            },
            {
                name = "Chemist",
                loadout = {
                    skillset = "chemist",
                    weapons = {
                        "weapon_sogknife",
                        "weapon_adrenaline",
                        "weapon_traitor_poison1",
                        "weapon_traitor_poison2",
                        "weapon_traitor_poison3",
                        "weapon_traitor_poison4",
                        "weapon_traitor_poison_consumable"
                    }
                }
            }
        }
    },
    hero = {
        title = "HERO",
        buttonTitle = "Hero",
        maxPoints = 16,
        convar = "hmcd_hero_loadout",
        saveFile = "zcity_hero_loadout.txt",
        presetFile = "zcity_hero_presets.txt",
        items = {
            ["weapon_px4beretta"] = {cost = 4, name = "Beretta PX4", desc = "Reliable sidearm with room for ammo or a suppressor."},
            ["weapon_glock17"] = {cost = 5, name = "Glock 17", desc = "Flexible pistol with strong attachment options."},
            ["weapon_hk_usp"] = {cost = 5, name = "HK USP", desc = "Steady .45 pistol with suppressor support."},
            ["weapon_remington870"] = {cost = 8, name = "Remington 870", desc = "Close range stopper with extra shell support."},
            ["weapon_kar98"] = {cost = 8, name = "Karabiner 98k", desc = "Heavy marksman pick that can take a scope and extra rounds."},
            ["ent_armor_vest3"] = {cost = 4, name = "Kevlar IIIA Vest", icon = "vgui/icons/armor01.png", desc = "Body armor that soaks torso hits."},
            ["ent_armor_helmet1"] = {cost = 2, name = "ACH Helmet III", icon = "vgui/icons/helmet.png", desc = "Ballistic helmet that protects the head."},
            ["ent_armor_helmet7"] = {cost = 2, name = "SSh-68 Helmet", icon = "entities/ent_jack_gmod_ezarmor_ssh68.png", desc = "Steel helmet that protects the head."},
            ["ent_armor_mask1"] = {cost = 2, name = "Ballistic Mask", icon = "vgui/icons/ballisticmask", desc = "Face armor that shields against hits."},
            ["ent_armor_mask2"] = {cost = 2, name = "M40 Gas Mask", icon = "vgui/icons/gasmask", desc = "Face mask offering light protection."},
            ["ent_armor_mask3"] = {cost = 2, name = "Welding Mask", icon = "entities/ent_jack_gmod_ezarmor_weldingkill.png", desc = "Face mask that soaks some hits."},
            ["weapon_remington870_long"] = {cost = 10, name = "Remington 870 Long Barrel", desc = "Long barrel pump-action shotgun."},
            ["weapon_remington870_sawed_off"] = {cost = 6, name = "Remington 870 Sawed-off", desc = "Compact sawed-off pump-action shotgun."},
            ["weapon_vpo209"] = {cost = 12, name = "VPO-209", desc = "Semi-auto carbine chambered in .366 TKM."},
            ["weapon_vpo136"] = {cost = 12, name = "VPO-136", desc = "Semi-auto carbine chambered in 7.62x39mm."},
            ["weapon_revolverm500"] = {cost = 12, name = "M500 Revolver", desc = "Five-shot revolver chambered in .500 S&W Magnum."},
            ["weapon_mosin"] = {cost = 8, name = "Mosin-Nagant M38", desc = "Bolt-action rifle chambered in 7.62x54mm."}
        },
        addons = {
            ["hero_px4_silencer"] = {cost = 2, name = "PX4 Suppressor", parent = "weapon_px4beretta", attachment = "supressor4", desc = "Keep the PX4 quieter."},
            ["hero_px4_ammo"] = {cost = 2, name = "PX4 Extra Ammo", parent = "weapon_px4beretta", desc = "Start with extra magazine."},
            ["hero_glock_silencer"] = {cost = 2, name = "Glock Suppressor", parent = "weapon_glock17", attachment = "supressor4", desc = "Suppress the Glock 17."},
            ["hero_glock_rmr"] = {cost = 2, name = "Glock RMR", parent = "weapon_glock17", attachment = "holo16", desc = "Adds a compact red dot."},
            ["hero_glock_laser"] = {cost = 1, name = "Glock Laser", parent = "weapon_glock17", attachment = "laser3", desc = "Adds a visible aiming laser."},
            ["hero_glock_ammo"] = {cost = 2, name = "Glock Extra Ammo", parent = "weapon_glock17", desc = "Start with extra magazine."},
            ["hero_usp_silencer"] = {cost = 2, name = "USP Suppressor", parent = "weapon_hk_usp", attachment = "supressor4", desc = "Suppress the USP."},
            ["hero_usp_ammo"] = {cost = 2, name = "USP Extra Ammo", parent = "weapon_hk_usp", desc = "Start with extra magazine."},
            ["hero_remington_ammo"] = {cost = 2, name = "870 Extra Shells", parent = "weapon_remington870", desc = "Start with extra shells."},
            ["hero_kar98_scope"] = {cost = 2, name = "Kar98 Scope", parent = "weapon_kar98", attachment = "optic12", desc = "Adds the Kar98 scope."},
            ["hero_kar98_ammo"] = {cost = 2, name = "Kar98 Extra Ammo", parent = "weapon_kar98", desc = "Start with extra rifle rounds."},
            ["hero_remington_sight"] = {cost = 2, name = "870 Sight", parent = "weapon_remington870", attachment = "holo16", desc = "Adds a sight to the Remington 870."},
            ["hero_remington_long_ammo"] = {cost = 2, name = "870 Long Extra Shells", parent = "weapon_remington870_long", desc = "Start with extra shells."},
            ["hero_remington_long_sight"] = {cost = 2, name = "870 Long Sight", parent = "weapon_remington870_long", attachment = "holo16", desc = "Adds a sight to the long barrel 870."},
            ["hero_remington_sawedoff_ammo"] = {cost = 2, name = "870 Sawed-off Extra Shells", parent = "weapon_remington870_sawed_off", desc = "Start with extra shells."},
            ["hero_remington_sawedoff_sight"] = {cost = 2, name = "870 Sawed-off Sight", parent = "weapon_remington870_sawed_off", attachment = "holo16", desc = "Adds a sight to the sawed-off 870."},
            ["hero_vpo209_silencer"] = {cost = 2, name = "VPO-209 Suppressor", parent = "weapon_vpo209", attachment = "supressor1", desc = "Suppress the VPO-209."},
            ["hero_vpo209_optic"] = {cost = 2, name = "VPO-209 Red Dot", parent = "weapon_vpo209", attachment = "holo16", desc = "Adds a red dot sight to the VPO-209."},
            ["hero_vpo209_ammo"] = {cost = 2, name = "VPO-209 Extra Ammo", parent = "weapon_vpo209", desc = "Start with extra magazine."},
            ["hero_vpo136_silencer"] = {cost = 2, name = "VPO-136 Suppressor", parent = "weapon_vpo136", attachment = "supressor1", desc = "Suppress the VPO-136."},
            ["hero_vpo136_optic"] = {cost = 2, name = "VPO-136 Red Dot", parent = "weapon_vpo136", attachment = "holo16", desc = "Adds a red dot sight to the VPO-136."},
            ["hero_vpo136_ammo"] = {cost = 2, name = "VPO-136 Extra Ammo", parent = "weapon_vpo136", desc = "Start with extra magazine."},
            ["hero_mosin_silencer"] = {cost = 2, name = "Mosin Suppressor", parent = "weapon_mosin", attachment = "supressor1", desc = "Suppress the Mosin."},
            ["hero_mosin_scope"] = {cost = 2, name = "Mosin Scope", parent = "weapon_mosin", attachment = "optic12", desc = "Adds a scope to the Mosin."},
            ["hero_mosin_ammo"] = {cost = 2, name = "Mosin Extra Ammo", parent = "weapon_mosin", desc = "Start with extra rounds."},
            ["hero_m500_ammo"] = {cost = 4, name = "M500 Extra Ammo", parent = "weapon_revolverm500", desc = "Start with 5 extra .500 S&W Magnum rounds."}
        },
        addonOrder = {
            ["weapon_px4beretta"] = {"hero_px4_silencer", "hero_px4_ammo"},
            ["weapon_glock17"] = {"hero_glock_silencer", "hero_glock_rmr", "hero_glock_laser", "hero_glock_ammo"},
            ["weapon_hk_usp"] = {"hero_usp_silencer", "hero_usp_ammo"},
            ["weapon_remington870"] = {"hero_remington_sight", "hero_remington_ammo"},
            ["weapon_remington870_long"] = {"hero_remington_long_sight", "hero_remington_long_ammo"},
            ["weapon_remington870_sawed_off"] = {"hero_remington_sawedoff_sight", "hero_remington_sawedoff_ammo"},
            ["weapon_kar98"] = {"hero_kar98_scope", "hero_kar98_ammo"},
            ["weapon_vpo209"] = {"hero_vpo209_silencer", "hero_vpo209_optic", "hero_vpo209_ammo"},
            ["weapon_vpo136"] = {"hero_vpo136_silencer", "hero_vpo136_optic", "hero_vpo136_ammo"},
            ["weapon_mosin"] = {"hero_mosin_silencer", "hero_mosin_scope", "hero_mosin_ammo"},
            ["weapon_revolverm500"] = {"hero_m500_ammo"}
        },
        exclusions = {},
        defaultPresets = {
            {
                name = "Street Cop",
                loadout = {
                    weapons = {
                        "weapon_glock17",
                        "hero_glock_rmr",
                        "hero_glock_laser",
                        "hero_glock_ammo"
                    }
                }
            },
            {
                name = "Shotgunner",
                loadout = {
                    weapons = {
                        "weapon_remington870",
                        "hero_remington_ammo",
                        "weapon_walkie_talkie"
                    }
                }
            },
            {
                name = "Hunter",
                loadout = {
                    weapons = {
                        "weapon_kar98",
                        "hero_kar98_scope",
                        "hero_kar98_ammo"
                    }
                }
            }
        }
    }
}

RoleConfigs.hero.items["weapon_walkie_talkie"] = {cost = 1, name = "Walkie-Talkie", desc = "Coordinate with the rest of the round."}

do
    local heroWeaponIds = {
        "weapon_px4beretta",
        "weapon_glock17",
        "weapon_hk_usp",
        "weapon_remington870",
        "weapon_remington870_long",
        "weapon_remington870_sawed_off",
        "weapon_kar98",
        "weapon_vpo209",
        "weapon_vpo136",
        "weapon_revolverm500",
        "weapon_mosin"
    }

    for _, weaponId in ipairs(heroWeaponIds) do
        RoleConfigs.hero.exclusions[weaponId] = RoleConfigs.hero.exclusions[weaponId] or {}
        for _, otherId in ipairs(heroWeaponIds) do
            if otherId ~= weaponId then
                RoleConfigs.hero.exclusions[weaponId][otherId] = true
            end
        end
    end

    -- Armor pieces sharing a body placement can't be worn together, so make them mutually exclusive.
    local armorSlots = {
        {"ent_armor_helmet1", "ent_armor_helmet7"},
        {"ent_armor_mask1", "ent_armor_mask2", "ent_armor_mask3"}
    }

    for _, slot in ipairs(armorSlots) do
        for _, armorId in ipairs(slot) do
            RoleConfigs.hero.exclusions[armorId] = RoleConfigs.hero.exclusions[armorId] or {}
            for _, otherId in ipairs(slot) do
                if otherId ~= armorId then
                    RoleConfigs.hero.exclusions[armorId][otherId] = true
                end
            end
        end
    end
end

local function IsArmorItem(id)
    return isstring(id) and string.StartWith(id, "ent_armor_")
end

local function GetSortedIdsByCost(sourceTable)
    local ids = {}
    for id in pairs(sourceTable or {}) do
        table.insert(ids, id)
    end
    table.sort(ids, function(a, b)
        local aInfo = sourceTable[a]
        local bInfo = sourceTable[b]
        if aInfo.cost == bInfo.cost then
            return aInfo.name < bInfo.name
        end
        return aInfo.cost > bInfo.cost
    end)
    return ids
end

for _, config in pairs(RoleConfigs) do
    config.itemOrder = GetSortedIdsByCost(config.items)
    config.skillsetOrder = GetSortedIdsByCost(config.skillsets)
end

local function HasWeaponConflict(config, selectedWeapons, weaponId)
    local exclusions = config.exclusions and config.exclusions[weaponId]
    if exclusions then
        for _, selectedId in ipairs(selectedWeapons) do
            if selectedId ~= weaponId and exclusions[selectedId] then
                return true
            end
        end
    end

    for _, selectedId in ipairs(selectedWeapons) do
        if selectedId ~= weaponId then
            local selectedExclusions = config.exclusions and config.exclusions[selectedId]
            if selectedExclusions and selectedExclusions[weaponId] then
                return true
            end
        end
    end

    return false
end

local function ReadSavedLoadout(config)
    if config.saveFile then
        local data = file.Read(config.saveFile, "DATA")
        if data and data ~= "" then
            local ok, parsed = pcall(util.JSONToTable, data)
            if ok and istable(parsed) then
                return parsed
            end
        end
    end
    local savedData = GetConVar(config.convar):GetString()
    if savedData and savedData ~= "" then
        local ok, parsed = pcall(util.JSONToTable, savedData)
        if ok and istable(parsed) then
            return parsed
        end
    end
    return {}
end

local function SanitizeLoadout(config, rawLoadout)
    local normalizedLoadout = {weapons = {}}
    if config.skillsets then
        normalizedLoadout.skillset = "none"
    end

    if type(rawLoadout) ~= "table" then
        rawLoadout = {}
    end

    if config.skillsets and type(rawLoadout.skillset) == "string" and config.skillsets[rawLoadout.skillset] then
        normalizedLoadout.skillset = rawLoadout.skillset
    end

    local totalPoints = 0
    if config.skillsets and config.skillsets[normalizedLoadout.skillset] then
        totalPoints = config.skillsets[normalizedLoadout.skillset].cost
    end

    local usedWeapons = {}
    local rawWeaponIds = {}
    if type(rawLoadout.weapons) == "table" then
        for k, v in pairs(rawLoadout.weapons) do
            local weaponId
            if type(v) == "string" then
                weaponId = v
            elseif type(k) == "string" and v == true then
                weaponId = k
            end

            if weaponId and not usedWeapons[weaponId] and (config.items[weaponId] or config.addons[weaponId]) then
                usedWeapons[weaponId] = true
                table.insert(rawWeaponIds, weaponId)
            end
        end
    end

    usedWeapons = {}
    for _, weaponId in ipairs(rawWeaponIds) do
        local baseInfo = config.items[weaponId]
        if baseInfo and not usedWeapons[weaponId] and not HasWeaponConflict(config, normalizedLoadout.weapons, weaponId) then
            local weaponCost = baseInfo.cost
            if totalPoints + weaponCost <= config.maxPoints then
                usedWeapons[weaponId] = true
                table.insert(normalizedLoadout.weapons, weaponId)
                totalPoints = totalPoints + weaponCost
            end
        end
    end

    for _, weaponId in ipairs(rawWeaponIds) do
        local addonInfo = config.addons[weaponId]
        if addonInfo and not usedWeapons[weaponId] and usedWeapons[addonInfo.parent] then
            local weaponCost = addonInfo.cost
            if totalPoints + weaponCost <= config.maxPoints then
                usedWeapons[weaponId] = true
                table.insert(normalizedLoadout.weapons, weaponId)
                totalPoints = totalPoints + weaponCost
            end
        end
    end

    return normalizedLoadout
end

local function GetLoadoutPoints(config, loadout)
    local currentPoints = 0

    for _, wep in pairs(loadout.weapons or {}) do
        if config.items[wep] then
            currentPoints = currentPoints + config.items[wep].cost
        elseif config.addons[wep] then
            currentPoints = currentPoints + config.addons[wep].cost
        end
    end

    if config.skillsets and config.skillsets[loadout.skillset] then
        currentPoints = currentPoints + config.skillsets[loadout.skillset].cost
    end

    return currentPoints
end

local RoleState = {}

for roleId, config in pairs(RoleConfigs) do
    RoleState[roleId] = {
        loadout = SanitizeLoadout(config, ReadSavedLoadout(config))
    }
end

local function SaveLoadout(roleId)
    local config = RoleConfigs[roleId]
    local state = RoleState[roleId]
    state.loadout = SanitizeLoadout(config, state.loadout)
    local dataStr = util.TableToJSON(state.loadout)
    if not isstring(dataStr) or dataStr == "" then
        dataStr = "{\"weapons\":[]}"
        if config.skillsets then
            dataStr = "{\"weapons\":[],\"skillset\":\"none\"}"
        end
    end

    if config.saveFile then
        file.Write(config.saveFile, dataStr)
    end

    local cv = GetConVar(config.convar)
    if cv then
        cv:SetString(dataStr)
    end
end

for roleId in pairs(RoleConfigs) do
    SaveLoadout(roleId)
end

-- ---------------------------------------------------------------------------
-- Weapon skins (the SKINS tab). Free cosmetics, the same for every role: {weapon_class = skin_id}.
-- The list of skins is hg.WeaponSkins (sh_weaponskins.lua); the server puts the chosen skin on every weapon of that
-- class the player picks up.
-- ---------------------------------------------------------------------------
local SKIN_FILE = "zcity_weapon_skins.txt"

local function SkinRegistry()
    return hg.WeaponSkins or {order = {}, list = {}}
end

local function ReadSavedSkins()
    local data = file.Read(SKIN_FILE, "DATA")
    if not data or data == "" then
        local cv = GetConVar("hmcd_weapon_skins")
        data = cv and cv:GetString() or ""
    end
    if data ~= "" then
        local ok, parsed = pcall(util.JSONToTable, data)
        if ok and istable(parsed) then return parsed end
    end
    return {}
end

local SkinState = ReadSavedSkins()

local function SaveSkins()
    local list = SkinRegistry().list
    -- only skins that exist, and only on the weapon they are made for
    for weaponClass, id in pairs(SkinState) do
        local def = list[id]
        if not def or def.weapon ~= weaponClass then SkinState[weaponClass] = nil end
    end

    local dataStr = util.TableToJSON(SkinState)
    if not isstring(dataStr) or dataStr == "" or next(SkinState) == nil then dataStr = "" end

    file.Write(SKIN_FILE, dataStr)
    local cv = GetConVar("hmcd_weapon_skins")
    if cv then cv:SetString(dataStr) end

    -- weapons already in hand get the new look too
    if net and hg.WeaponSkins then
        net.Start("hg_weapon_skins_apply")
        net.SendToServer()
    end
end

-- ===========================================================================
-- Loadout screen (docked page of the main menu)
-- Same layout for every role: role tabs on top, category tabs, item cards, attachments, item info,
-- the figure + "your loadout" list on the right and the preset controls at the bottom.
-- The data side (configs, saving, conflicts, points) is the code above and did not change.
-- ===========================================================================
hg.UIKit = hg.UIKit or {}
local K = hg.UIKit
-- the palette lives in the kit; read it lazily so the load order does not matter
local c = setmetatable({}, {__index = function(_, key) return K.c[key] end})

local function U(n)
    return math.floor(n * ScrH() / 1080 + 0.5)
end

local function CreateLoadoutFonts()
    local function make(name, size, weight)
        surface.CreateFont(name, {font = "Arial", size = U(size), weight = weight, antialias = true, extended = true})
    end
    make("ZC_LO_Name", 17, 700)
    make("ZC_LO_Pts", 24, 700)
    make("ZC_LO_Tiny", 12, 700)
    make("ZC_LO_Body", 17, 500)
end
hook.Add("OnScreenSizeChanged", "ZCity_Loadout_Fonts2", CreateLoadoutFonts)
CreateLoadoutFonts()

local ROLE_TABS = {
    {id = "traits", label = "TRAITS"},
    {id = "hero", label = "HERO"},
    {id = "traitor", label = "TRAITOR"},
}

local CATEGORY_ORDER = {"skillset", "primary", "sidearm", "melee", "thrown", "medical", "poison", "armor", "utility"}
local CATEGORY_NAME = {
    skillset = "SKILLSET", primary = "PRIMARY", sidearm = "SIDEARM", melee = "MELEE", thrown = "THROWN",
    medical = "MEDICAL", poison = "POISON", armor = "ARMOR", utility = "UTILITY", skins = "SKINS",
}

local ITEM_CATEGORY = {
    weapon_px4beretta = "sidearm", weapon_glock17 = "sidearm", weapon_hk_usp = "sidearm",
    weapon_revolverm500 = "sidearm", weapon_p22 = "sidearm", weapon_taser = "sidearm",
    weapon_remington870 = "primary", weapon_remington870_long = "primary", weapon_remington870_sawed_off = "primary",
    weapon_kar98 = "primary", weapon_vpo209 = "primary", weapon_vpo136 = "primary", weapon_mosin = "primary",
    weapon_buck200knife = "melee", weapon_sogknife = "melee",
    weapon_hg_rgd_tpik = "thrown", weapon_hg_shuriken = "thrown", weapon_hg_smokenade_tpik = "thrown", weapon_traitor_ied = "thrown",
    weapon_adrenaline = "medical",
    weapon_traitor_poison1 = "poison", weapon_traitor_poison2 = "poison", weapon_traitor_poison3 = "poison",
    weapon_traitor_poison4 = "poison", weapon_traitor_poison_consumable = "poison",
}

local function GetItemCategory(id)
    if IsArmorItem(id) then return "armor" end
    if ITEM_CATEGORY[id] then return ITEM_CATEGORY[id] end
    local lower = string.lower(id)
    if string.find(lower, "knife", 1, true) then return "melee" end
    if string.find(lower, "nade", 1, true) or string.find(lower, "grenade", 1, true) then return "thrown" end
    if string.find(lower, "poison", 1, true) then return "poison" end
    return "utility"
end

local function SortedByCostUp(ids, source)
    table.sort(ids, function(a, b)
        local ia, ib = source[a], source[b]
        if ia.cost == ib.cost then return ia.name < ib.name end
        return ia.cost < ib.cost
    end)
    return ids
end

-- list of {key, ids} for one role, in a fixed order; empty categories are left out
local function GetCategories(config)
    if config.categories then return config.categories end

    local byKey = {}
    for id in pairs(config.items) do
        local key = GetItemCategory(id)
        byKey[key] = byKey[key] or {}
        table.insert(byKey[key], id)
    end

    local list = {}
    if config.skillsets and next(config.skillsets) then
        local ids = {}
        for id in pairs(config.skillsets) do table.insert(ids, id) end
        table.insert(list, {key = "skillset", ids = SortedByCostUp(ids, config.skillsets), isSkill = true})
    end
    for _, key in ipairs(CATEGORY_ORDER) do
        if byKey[key] then
            table.insert(list, {key = key, ids = SortedByCostUp(byKey[key], config.items)})
        end
    end

    local skinIds = {}
    for _, id in ipairs(SkinRegistry().order or {}) do
        if SkinRegistry().list[id] then table.insert(skinIds, id) end
    end
    if #skinIds > 0 then
        table.insert(list, {key = "skins", ids = skinIds, isSkin = true})
    end

    config.categories = list
    return list
end

-- ---------------------------------------------------------------------------
-- Item art / text (same sources the old preview used)
-- ---------------------------------------------------------------------------
local iconCache = {}

local function GetItemIcon(config, id)
    local cached = iconCache[id]
    if cached ~= nil then return cached or nil end

    local info = config.items[id] or config.addons[id]
    local mat
    if info then
        local swep = weapons.GetStored(id)
        if swep then
            if swep.WepSelectIcon then
                if isstring(swep.WepSelectIcon) and swep.WepSelectIcon ~= "" then
                    mat = Material(swep.WepSelectIcon)
                elseif type(swep.WepSelectIcon) == "IMaterial" then
                    mat = swep.WepSelectIcon
                end
            end
            if not mat and isstring(swep.IconOverride) and swep.IconOverride ~= "" then
                mat = Material(swep.IconOverride)
            end
        elseif info.attachment and hg.attachmentsIcons and hg.attachmentsIcons[info.attachment] then
            mat = Material(hg.attachmentsIcons[info.attachment])
        end

        if not mat and isstring(info.icon) and info.icon ~= "" then
            mat = Material(info.icon)
        end
    end

    iconCache[id] = mat or false
    return mat
end

-- skillset art: white silhouettes in materials/static/skillsets (chemist / infiltrator / assassin / damned)
local SKILLSET_ART = {chemist = true, infiltrator = true, assassin = true, damned = true}
local skillIcons = {}

local function GetSkillIcon(id)
    local cached = skillIcons[id]
    if cached ~= nil then return cached or nil end

    local mat
    if SKILLSET_ART[id] then
        mat = Material("static/skillsets/" .. id .. ".png", "smooth")
    end
    skillIcons[id] = mat or false
    return mat
end

-- skin art: the skin texture itself (an unlit material made for the menu)
local skinArt = {}

local function GetSkinArt(id)
    local cached = skinArt[id]
    if cached ~= nil then return cached or nil end

    local def = SkinRegistry().list[id]
    local mat = def and def.preview and Material(def.preview, "smooth") or nil
    if mat and mat:IsError() then mat = nil end
    skinArt[id] = mat or false
    return mat
end

local function GetItemDesc(config, id, isSkill)
    if isSkill then
        local info = config.skillsets[id]
        return info and info.desc or ""
    end
    local info = config.items[id] or config.addons[id]
    if not info then return "" end
    local desc = info.desc or "No description available."
    local swep = weapons.GetStored(id)
    if swep and isstring(swep.Instructions) and swep.Instructions ~= "" then
        desc = swep.Instructions
    end
    return desc
end

local function DrawFitted(mat, x, y, w, h, alpha)
    local mw = math.max(mat:Width(), 1)
    local mh = math.max(mat:Height(), 1)
    local scale = math.min(w / mw, h / mh)
    local dw, dh = mw * scale, mh * scale
    surface.SetDrawColor(255, 255, 255, alpha or 255)
    surface.SetMaterial(mat)
    surface.DrawTexturedRect(x + (w - dw) / 2, y + (h - dh) / 2, dw, dh)
end

local function DrawDashedRect(x, y, w, h, col)
    local dash, gap = U(8), U(6)
    surface.SetDrawColor(col)
    local px = 0
    while px < w do
        local len = math.min(dash, w - px)
        surface.DrawRect(x + px, y, len, 1)
        surface.DrawRect(x + px, y + h - 1, len, 1)
        px = px + dash + gap
    end
    local py = 0
    while py < h do
        local len = math.min(dash, h - py)
        surface.DrawRect(x, y + py, 1, len)
        surface.DrawRect(x + w - 1, y + py, 1, len)
        py = py + dash + gap
    end
end

-- ---------------------------------------------------------------------------
-- The figure on the right (same traced dummy as the autopsy report)
-- ---------------------------------------------------------------------------
local FIGURE_ORDER = {"lleg", "rleg", "larm", "rarm", "belly", "chest", "head"}

local function DrawFigure(cx, top, H, hot)
    local parts = hg.StaticMenu and hg.StaticMenu.DummyParts
    if not parts then return end

    for _, name in ipairs(FIGURE_ORDER) do
        local def = parts[name]
        if def then
            if hot[name] then
                surface.SetDrawColor(255, 74, 43, 255)
            else
                surface.SetDrawColor(34, 34, 36, 255)
            end
            local t = def.tris
            for i = 1, #t - 5, 6 do
                K.Poly({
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

-- where the labels on the figure point, as fractions of the figure height
local ARMOR_ANCHOR = {
    helmet = {0.002, 0.045, "HELMET", "head"},
    mask = {0.002, 0.085, "MASK", "head"},
    vest = {0, 0.235, "VEST", "chest"},
}

local function GetArmorSlot(id)
    if string.find(id, "helmet", 1, true) then return "helmet" end
    if string.find(id, "mask", 1, true) then return "mask" end
    return "vest"
end

-- ---------------------------------------------------------------------------
-- Presets (same files as before)
-- ---------------------------------------------------------------------------
local function LoadUserPresets(config)
    local data = file.Read(config.presetFile, "DATA")
    if data then
        return util.JSONToTable(data) or {}
    end
    return {}
end

local function SaveUserPresets(config, presets)
    file.Write(config.presetFile, util.TableToJSON(presets))
end

local function StyleMenu(menu)
    menu.Paint = function(self, w, h)
        surface.SetDrawColor(14, 14, 16, 250)
        surface.DrawRect(0, 0, w, h)
        K.Outline(0, 0, w, h, Color(255, 255, 255, 60))
    end
end

local function StyleOption(opt)
    opt:SetFont("ZC_K_Small")
    opt:SetTextColor(c.text)
    opt.Paint = function(self, w, h)
        if self:IsHovered() then
            surface.SetDrawColor(255, 74, 43, 235)
            surface.DrawRect(0, 0, w, h)
            self:SetTextColor(c.ink)
        else
            self:SetTextColor(c.text)
        end
    end
end

-- ---------------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------------
hg.LoadoutLastRole = hg.LoadoutLastRole or "hero"
local lastCategory = {}
local presetName = {}

function hg.DrawLoadoutMenu(parentPanel)
    local roleId = hg.LoadoutLastRole
    if roleId ~= "traits" and not RoleConfigs[roleId] then roleId = "hero" end
    local config, state

    local categories
    local catKey
    local focus -- {id=, isSkill=, name=, cost=, desc=} of the item last hovered or clicked

    local root = vgui.Create("DPanel", parentPanel)
    root:Dock(FILL)
    root.Paint = function() end
    K.FadeIn(root)

    local header, footer, body, mainPanel, traitsPanel
    local catBar, scroll, grid, attach, info, preview, listPanel
    local SetRole, SetCategory, BuildGrid, BuildCatBar, RebuildAttach, SetFocus

    local function IsSelected(id)
        return table.HasValue(state.loadout.weapons, id)
    end

    local function IsBlocked(id)
        return not IsSelected(id) and HasWeaponConflict(config, state.loadout.weapons, id)
    end

    local function Points()
        return GetLoadoutPoints(config, state.loadout)
    end

    local function Deny()
        surface.PlaySound("buttons/button10.wav")
    end

    local function Commit()
        SaveLoadout(roleId)
        presetName[roleId] = nil
        RebuildAttach()
        surface.PlaySound(SOUND_MENU_SELECT)
    end

    local function ToggleItem(id)
        local itemInfo = config.items[id]
        if not itemInfo then return end

        if IsBlocked(id) then
            Deny()
            return
        end

        if IsSelected(id) then
            table.RemoveByValue(state.loadout.weapons, id)
            for _, addonId in ipairs(config.addonOrder[id] or {}) do
                table.RemoveByValue(state.loadout.weapons, addonId)
            end
        else
            if Points() + itemInfo.cost > config.maxPoints then
                Deny()
                return
            end
            table.insert(state.loadout.weapons, id)
        end
        Commit()
    end

    local function ToggleAddon(parentId, addonId)
        local addonInfo = config.addons[addonId]
        if not addonInfo then return end

        if not IsSelected(parentId) then
            Deny()
            return
        end

        if IsSelected(addonId) then
            table.RemoveByValue(state.loadout.weapons, addonId)
        else
            if Points() + addonInfo.cost > config.maxPoints then
                Deny()
                return
            end
            table.insert(state.loadout.weapons, addonId)
        end
        Commit()
    end

    local function PickSkillset(id)
        local skill = config.skillsets[id]
        if not skill then return end

        local oldSkill = config.skillsets[state.loadout.skillset]
        local oldCost = oldSkill and oldSkill.cost or 0
        if Points() + (skill.cost - oldCost) > config.maxPoints then
            Deny()
            return
        end

        state.loadout.skillset = id
        Commit()
    end

    local function IsSkinOn(id)
        local def = SkinRegistry().list[id]
        return def ~= nil and SkinState[def.weapon] == id
    end

    local function PickSkin(id)
        local def = SkinRegistry().list[id]
        if not def then return end

        -- clicking the worn skin takes it off again
        if SkinState[def.weapon] == id then
            SkinState[def.weapon] = nil
        else
            SkinState[def.weapon] = id
        end
        SaveSkins()
        surface.PlaySound(SOUND_MENU_SELECT)
    end

    local function ApplyLoadout(newLoadout, name)
        state.loadout = SanitizeLoadout(config, table.Copy(newLoadout or {}))
        SaveLoadout(roleId)
        presetName[roleId] = name
        RebuildAttach()
        surface.PlaySound(SOUND_MENU_SELECT)
    end

    local function CategoryHasSelected(cat)
        for _, id in ipairs(cat.ids) do
            if cat.isSkin then
                if IsSkinOn(id) then return true end
            elseif cat.isSkill then
                if state.loadout.skillset == id and id ~= "none" then return true end
            elseif IsSelected(id) then
                return true
            end
        end
        return false
    end

    -- -----------------------------------------------------------------------
    -- Header: title, role tabs, points
    -- -----------------------------------------------------------------------
    header = vgui.Create("DPanel", root)
    header:Dock(TOP)
    header:SetTall(U(118))
    header.Tabs = {}

    local TAB_W, TAB_H = U(124), U(40)

    for _, tab in ipairs(ROLE_TABS) do
        local btn = vgui.Create("DButton", header)
        btn:SetText("")
        btn:SetCursor("hand")
        btn:SetSize(TAB_W, TAB_H)
        btn.Hover = 0
        btn.Active = 0
        btn.Think = function(self)
            self.Hover = LerpFT(0.25, self.Hover, self:IsHovered() and 1 or 0)
            self.Active = LerpFT(0.25, self.Active, roleId == tab.id and 1 or 0)
        end
        btn.Paint = function(self, w, h)
            local slant = U(8)
            local a = self.Active
            if a > 0.02 then
                surface.SetDrawColor(255, 74, 43, 255)
            else
                local v = Lerp(self.Hover, 26, 44)
                surface.SetDrawColor(v, v, v + 2, 240)
            end
            K.Slanted(0, 0, w, h, slant)
            K.Text(tab.label, "ZC_K_Btn", w / 2 - slant / 2, h / 2, a > 0.5 and c.ink or c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return true
        end
        btn.DoClick = function()
            surface.PlaySound(K.SoundClick)
            if roleId ~= tab.id then SetRole(tab.id) end
        end
        header.Tabs[#header.Tabs + 1] = btn
    end

    header.PerformLayout = function(self, w, h)
        local total = #self.Tabs * TAB_W
        local x = w - total
        for _, btn in ipairs(self.Tabs) do
            btn:SetPos(x, U(6))
            x = x + TAB_W
        end
    end

    header.Paint = function(self, w, h)
        K.Text("STATIC / LOADOUT", "ZC_K_Kicker", U(2), U(10), c.label)
        K.Text("LOADOUT", "ZC_K_Title", 0, U(30), c.text)

        local sub
        if roleId == "traits" then
            sub = "TRAITS APPLY TO EVERY ROLE"
        else
            sub = string.upper(config.title) .. " / " .. config.maxPoints .. " POINTS TO SPEND"
        end
        K.Text(sub, "ZC_K_Kicker", U(2), U(86), c.label)

        K.Box(0, h - 1, w, 1, c.line)
        K.Box(0, h - 2, U(120), 2, c.accent)

        if roleId ~= "traits" and config then
            local used = Points()
            local maxPts = config.maxPoints
            local right = w
            local labelX = w - #self.Tabs * TAB_W
            local barX = labelX + U(62)
            local barW = right - U(96) - barX
            local barY = U(66)

            K.Text("POINTS", "ZC_K_Kicker", labelX, barY + U(6), c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Box(barX, barY, barW, U(10), Color(255, 255, 255, 22))
            K.Box(barX, barY, math.floor(barW * math.Clamp(used / maxPts, 0, 1)), U(10), c.accent)

            local maxText = " / " .. maxPts
            K.Text(maxText, "ZC_K_Small", right, barY + U(6), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            K.Text(tostring(used), "ZC_K_Mid", right - U(54), barY + U(6), c.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
    end

    -- -----------------------------------------------------------------------
    -- Footer: autosave note, preset dropdown, reset, save as preset
    -- -----------------------------------------------------------------------
    footer = vgui.Create("DPanel", root)
    footer:Dock(BOTTOM)
    footer:SetTall(U(64))
    footer.Paint = function(self, w, h)
        K.Box(0, 0, w, 1, c.line)
        if roleId == "traits" then return end
        K.Box(U(2), h / 2 - U(3), U(7), U(7), c.accent)
        K.Text("CHANGES SAVE AUTOMATICALLY", "ZC_K_Kicker", U(20), h / 2, c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local presetBtn = vgui.Create("DButton", footer)
    presetBtn:SetText("")
    presetBtn:SetCursor("hand")
    presetBtn:SetSize(U(270), U(36))
    presetBtn.Hover = 0
    presetBtn.Think = function(self)
        self.Hover = LerpFT(0.25, self.Hover, self:IsHovered() and 1 or 0)
    end
    presetBtn.Paint = function(self, w, h)
        local v = Lerp(self.Hover, 26, 44)
        surface.SetDrawColor(v, v, v + 2, 240)
        surface.DrawRect(0, 0, w, h)
        K.Outline(0, 0, w, h, Color(255, Lerp(self.Hover, 255, 74), Lerp(self.Hover, 255, 43), 50 + 130 * self.Hover))
        K.Text("PRESET", "ZC_K_Kicker", U(12), h / 2, c.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local name = presetName[roleId] or "CUSTOM"
        K.Text(K.Fit(string.upper(name), "ZC_K_Btn", w - U(100)), "ZC_K_Btn", U(74), h / 2, c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        K.Text("v", "ZC_K_Btn", w - U(14), h / 2, c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return true
    end

    local function SaveCurrentAsPreset()
        local userPresets = LoadUserPresets(config)
        Derma_StringRequest("New Preset", "Enter a name for the new preset:", "Custom Preset " .. (#userPresets + 1), function(text)
            if not text or text == "" then return end
            table.insert(userPresets, {name = text, loadout = table.Copy(state.loadout)})
            SaveUserPresets(config, userPresets)
            presetName[roleId] = text
            surface.PlaySound(SOUND_MENU_SELECT)
        end)
    end

    presetBtn.DoClick = function(self)
        surface.PlaySound(K.SoundClick)
        local menu = DermaMenu()
        StyleMenu(menu)

        local function add(m, text, fn)
            local opt = m:AddOption(text, fn)
            StyleOption(opt)
            return opt
        end

        for _, preset in ipairs(config.defaultPresets or {}) do
            add(menu, preset.name, function() ApplyLoadout(preset.loadout, preset.name) end)
        end

        local userPresets = LoadUserPresets(config)
        if #userPresets > 0 then
            menu:AddSpacer()
            for i, preset in ipairs(userPresets) do
                local sub, subOpt = menu:AddSubMenu(preset.name)
                StyleMenu(sub)
                StyleOption(subOpt)
                add(sub, "Load", function() ApplyLoadout(preset.loadout, preset.name) end)
                add(sub, "Delete", function()
                    local fresh = LoadUserPresets(config)
                    table.remove(fresh, i)
                    SaveUserPresets(config, fresh)
                    if presetName[roleId] == preset.name then presetName[roleId] = nil end
                    surface.PlaySound(SOUND_MENU_SELECT)
                end)
            end
        end

        menu:AddSpacer()
        add(menu, "+ Save current as preset", SaveCurrentAsPreset)

        local x, y = self:LocalToScreen(0, self:GetTall())
        menu:Open(x, y, false, self)
    end

    local resetBtn = K.Button(footer, "Reset", function()
        local empty = {weapons = {}}
        if config.skillsets then empty.skillset = "none" end
        ApplyLoadout(empty, nil)
    end, false)

    local saveBtn = K.Button(footer, "Save as preset", function() SaveCurrentAsPreset() end, true)

    footer.PerformLayout = function(self, w, h)
        saveBtn:SetPos(w - saveBtn:GetWide(), (h - saveBtn:GetTall()) / 2)
        resetBtn:SetPos(saveBtn:GetX() - resetBtn:GetWide() - U(10), (h - resetBtn:GetTall()) / 2)
        presetBtn:SetPos(resetBtn:GetX() - presetBtn:GetWide() - U(24), (h - presetBtn:GetTall()) / 2)
    end

    -- -----------------------------------------------------------------------
    -- Body
    -- -----------------------------------------------------------------------
    body = vgui.Create("DPanel", root)
    body:Dock(FILL)
    body:DockMargin(0, U(16), 0, U(10))
    body.Paint = function() end

    -- the TRAITS tab: nothing to show yet
    traitsPanel = vgui.Create("DPanel", body)
    traitsPanel:Dock(FILL)
    traitsPanel.Paint = function(self, w, h)
        local slot = U(150)
        local gap = U(24)
        local total = slot * 3 + gap * 2
        local x0 = (w - total) / 2
        local y0 = h / 2 - slot / 2 - U(30)

        for i = 0, 2 do
            local x = x0 + i * (slot + gap)
            surface.SetDrawColor(255, 255, 255, 6)
            surface.DrawRect(x, y0, slot, slot)
            DrawDashedRect(x, y0, slot, slot, Color(255, 255, 255, 70))
            local mx, my = x + slot / 2, y0 + slot / 2 - U(8)
            surface.SetDrawColor(255, 255, 255, 60)
            surface.DrawRect(mx - U(11), my, U(22), 1)
            surface.DrawRect(mx, my - U(11), 1, U(22))
            K.Text("SLOT " .. (i + 1), "ZC_LO_Tiny", mx, y0 + slot - U(22), c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        K.Text("NOTHING HERE YET", "ZC_K_Mid", w / 2, y0 + slot + U(42), c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        K.Text("TRAITS WILL SHOW UP HERE. THEY ARE THE SAME FOR EVERY ROLE.", "ZC_K_Kicker", w / 2, y0 + slot + U(72), c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    mainPanel = vgui.Create("DPanel", body)
    mainPanel:Dock(FILL)
    mainPanel.Paint = function() end

    -- right column
    local right = vgui.Create("DPanel", mainPanel)
    right:Dock(RIGHT)
    right:SetWide(U(350))
    right:DockMargin(U(30), 0, 0, 0)
    right.Paint = function() end

    preview = vgui.Create("DPanel", right)
    preview:Dock(TOP)
    preview:SetTall(U(300))
    preview.Paint = function(self, w, h)
        surface.SetDrawColor(c.card2)
        surface.DrawRect(0, 0, w, h)
        K.Box(0, 0, U(70), 2, c.accent)
        K.Text("[ PREVIEW ]", "ZC_K_Kicker", w / 2, U(16), c.label, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        local figH = h - U(54)
        local cx = w * 0.36
        local top = U(34)

        local hot = {}
        local labels = {}
        if config then
            for _, id in ipairs(state.loadout.weapons) do
                if IsArmorItem(id) then
                    local slot = GetArmorSlot(id)
                    local anchor = ARMOR_ANCHOR[slot]
                    hot[anchor[4]] = true
                    labels[#labels + 1] = anchor
                end
            end
        end

        DrawFigure(cx, top, figH, hot)

        for _, anchor in ipairs(labels) do
            local ax, ay = cx + anchor[1] * figH, top + anchor[2] * figH
            local lw, lh = U(86), U(22)
            local lx, ly = w - lw - U(12), ay - lh / 2
            surface.SetDrawColor(255, 74, 43, 200)
            surface.DrawLine(ax, ay, lx, ay)
            surface.DrawRect(ax - 2, ay - 2, 4, 4)
            surface.SetDrawColor(11, 11, 12, 255)
            surface.DrawRect(lx, ly, lw, lh)
            K.Outline(lx, ly, lw, lh, Color(255, 255, 255, 90))
            K.Text(anchor[3], "ZC_LO_Tiny", lx + lw / 2, ly + lh / 2, c.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    listPanel = vgui.Create("DPanel", right)
    listPanel:Dock(FILL)
    listPanel:DockMargin(0, U(14), 0, 0)
    listPanel.Paint = function(self, w, h)
        K.Text("YOUR LOADOUT", "ZC_K_Kicker", 0, U(12), c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        K.Text(Points() .. " / " .. config.maxPoints, "ZC_K_Kicker", w, U(12), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        K.Box(0, U(26), w, 1, c.line)
        K.Box(0, U(25), U(26), 2, c.accent)

        local rows = {}
        local skill = config.skillsets and config.skillsets[state.loadout.skillset]
        if skill and state.loadout.skillset ~= "none" then
            rows[#rows + 1] = {"SKILLSET", skill.name, skill.cost}
        end

        local items = {}
        for _, id in ipairs(state.loadout.weapons) do
            if config.items[id] then items[#items + 1] = id end
        end
        local function catIndex(id)
            for i, key in ipairs(CATEGORY_ORDER) do
                if key == GetItemCategory(id) then return i end
            end
            return 99
        end
        table.sort(items, function(a, b)
            local ca, cb = catIndex(a), catIndex(b)
            if ca ~= cb then return ca < cb end
            return config.items[a].cost > config.items[b].cost
        end)
        for _, id in ipairs(items) do
            rows[#rows + 1] = {CATEGORY_NAME[GetItemCategory(id)], config.items[id].name, config.items[id].cost}
            for _, addonId in ipairs(config.addonOrder[id] or {}) do
                if IsSelected(addonId) then
                    rows[#rows + 1] = {"ATTACHMENT", config.addons[addonId].name, config.addons[addonId].cost}
                end
            end
        end

        for _, id in ipairs(SkinRegistry().order or {}) do
            local def = SkinRegistry().list[id]
            if def and SkinState[def.weapon] == id then
                rows[#rows + 1] = {"SKIN", def.name, "FREE"}
            end
        end

        if #rows == 0 then
            K.Text("NOTHING EQUIPPED YET", "ZC_K_Kicker", w / 2, U(70), c.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end

        local avail = h - U(36)
        local rowH = math.min(U(30), math.floor(avail / #rows))
        local y = U(34)
        for i, row in ipairs(rows) do
            if i % 2 == 1 then K.Box(0, y, w, rowH - 2, Color(255, 255, 255, 8)) end
            K.Text(row[1], "ZC_LO_Tiny", U(10), y + rowH / 2 - 1, c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Text(K.Fit(row[2], "ZC_K_Small", w - U(170)), "ZC_K_Small", U(104), y + rowH / 2 - 1, c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            K.Text(tostring(row[3]), "ZC_K_Small", w - U(10), y + rowH / 2 - 1, c.text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            y = y + rowH
        end
    end

    -- left column
    local left = vgui.Create("DPanel", mainPanel)
    left:Dock(FILL)
    left.Paint = function() end

    catBar = vgui.Create("DPanel", left)
    catBar:Dock(TOP)
    catBar:SetTall(U(40))
    catBar:DockMargin(0, 0, 0, U(14))
    catBar.Paint = function() end

    info = vgui.Create("DPanel", left)
    info:Dock(BOTTOM)
    info:SetTall(U(120))
    info:DockMargin(0, U(8), 0, 0)
    info.Paint = function(self, w, h)
        K.Text("ITEM INFO", "ZC_K_Kicker", 0, U(10), c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        K.Box(0, U(24), w, 1, c.line)
        K.Box(0, U(23), U(26), 2, c.accent)

        if not focus then
            K.Text("Hover over an item to see what it does.", "ZC_LO_Body", 0, U(42), c.dim)
            return
        end

        K.Text(focus.name, "ZC_K_Text", 0, U(32), c.text)
        K.Text(focus.isSkin and "FREE" or (focus.cost .. " PTS"), "ZC_K_Btn", w, U(44), c.accent, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        local lines = K.Wrap(focus.desc, "ZC_LO_Body", w, 3)
        for i, line in ipairs(lines) do
            K.Text(line, "ZC_LO_Body", 0, U(64) + (i - 1) * U(20), c.dim)
        end
    end

    attach = vgui.Create("DPanel", left)
    attach:Dock(BOTTOM)
    attach:SetTall(U(112))
    attach:DockMargin(0, U(8), 0, 0)
    attach.Buttons = {}
    attach.Paint = function(self, w, h)
        local count = self.AttachParent and #self.Buttons or 0
        local title = "ATTACHMENTS"
        if self.AttachParent then
            title = title .. " / " .. string.upper(self.AttachParent.name)
        end
        K.Text(title, "ZC_K_Kicker", 0, U(10), c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if self.AttachParent then
            local on = 0
            for _, btn in ipairs(self.Buttons) do
                if IsSelected(btn.AddonId) then on = on + 1 end
            end
            K.Text(on .. " / " .. count, "ZC_K_Kicker", w, U(10), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
        K.Box(0, U(24), w, 1, c.line)
        K.Box(0, U(23), U(26), 2, c.accent)

        if self.Hint then
            K.Text(self.Hint, "ZC_K_Kicker", 0, U(52), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    attach.PerformLayout = function(self, w, h)
        local n = #self.Buttons
        if n == 0 then return end
        local cols = math.min(n, 3)
        local gap = U(8)
        local bw = math.floor((w - gap * (cols - 1)) / cols)
        local bh = U(34)
        for i, btn in ipairs(self.Buttons) do
            local col = (i - 1) % cols
            local row = math.floor((i - 1) / cols)
            btn:SetPos(col * (bw + gap), U(34) + row * (bh + gap))
            btn:SetSize(bw, bh)
        end
    end

    scroll = vgui.Create("DScrollPanel", left)
    scroll:Dock(FILL)
    K.SkinScroll(scroll)

    grid = vgui.Create("DPanel", scroll)
    grid:Dock(TOP)
    grid.Cards = {}
    grid.Paint = function() end
    grid.PerformLayout = function(self, w, h)
        local n = #self.Cards
        if n == 0 then return end
        local cols = w >= U(520) and 3 or 2
        local gap = U(14)
        local cw = math.floor((w - gap * (cols - 1)) / cols)
        local ch = U(150)
        for i, card in ipairs(self.Cards) do
            local col = (i - 1) % cols
            local row = math.floor((i - 1) / cols)
            card:SetPos(col * (cw + gap), row * (ch + gap))
            card:SetSize(cw, ch)
        end
        local rows = math.ceil(n / cols)
        local total = rows * ch + (rows - 1) * gap + U(6)
        if self:GetTall() ~= total then
            self:SetTall(total)
        end
    end

    -- -----------------------------------------------------------------------
    -- Pieces that are rebuilt
    -- -----------------------------------------------------------------------
    SetFocus = function(id, isSkill, isSkin)
        if focus and focus.id == id and focus.isSkill == isSkill and focus.isSkin == isSkin then return end

        if isSkin then
            local def = SkinRegistry().list[id]
            if not def then return end
            focus = {id = id, isSkin = true, name = def.name, cost = 0, desc = def.desc or ""}
            RebuildAttach()
            return
        end

        local source = isSkill and config.skillsets[id] or (config.items[id] or config.addons[id])
        if not source then return end

        focus = {
            id = id,
            isSkill = isSkill,
            name = source.name,
            cost = source.cost,
            desc = GetItemDesc(config, id, isSkill),
        }
        RebuildAttach()
    end

    RebuildAttach = function()
        for _, btn in ipairs(attach.Buttons) do
            if IsValid(btn) then btn:Remove() end
        end
        attach.Buttons = {}
        attach.AttachParent = nil
        attach.Hint = nil

        if not focus then
            attach.Hint = "HOVER OR PICK AN ITEM TO SEE ITS ATTACHMENTS."
            return
        end
        if focus.isSkill then
            attach.Hint = "SKILLSETS HAVE NO ATTACHMENTS."
            return
        end
        if focus.isSkin then
            attach.Hint = "SKINS ARE FREE. CLICK THE WORN SKIN TO TAKE IT OFF."
            return
        end

        local order = config.addonOrder[focus.id]
        if not order or #order == 0 then
            attach.Hint = "THIS ITEM HAS NO ATTACHMENTS."
            return
        end

        local parentId = focus.id
        attach.AttachParent = {id = parentId, name = focus.name}

        for _, addonId in ipairs(order) do
            local addonInfo = config.addons[addonId]
            if addonInfo then
                local btn = vgui.Create("DButton", attach)
                btn:SetText("")
                btn:SetCursor("hand")
                btn.AddonId = addonId
                btn.Hover = 0
                btn.Think = function(self)
                    self.Hover = LerpFT(0.25, self.Hover, self:IsHovered() and 1 or 0)
                end
                btn.Paint = function(self, w, h)
                    local on = IsSelected(addonId)
                    local usable = IsSelected(parentId)
                    local v = Lerp(self.Hover, 26, 40)
                    surface.SetDrawColor(v, v, v + 2, 240)
                    surface.DrawRect(0, 0, w, h)
                    if on then K.Box(0, 0, U(3), h, c.accent) end

                    local bx, bs = U(12), U(16)
                    surface.SetDrawColor(255, 255, 255, usable and 120 or 50)
                    K.Outline(bx, h / 2 - bs / 2, bs, bs, Color(255, 255, 255, usable and 130 or 50))
                    if on then K.Box(bx + 3, h / 2 - bs / 2 + 3, bs - 6, bs - 6, c.accent) end

                    local col = usable and c.text or c.dim
                    K.Text(K.Fit(addonInfo.name, "ZC_K_Small", w - U(80)), "ZC_K_Small", bx + bs + U(10), h / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    K.Text("+" .. addonInfo.cost, "ZC_K_Btn", w - U(10), h / 2, on and c.accent or c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    return true
                end
                btn.DoClick = function()
                    ToggleAddon(parentId, addonId)
                end
                table.insert(attach.Buttons, btn)
            end
        end
        attach:InvalidateLayout(true)
    end

    BuildGrid = function()
        for _, card in ipairs(grid.Cards) do
            if IsValid(card) then card:Remove() end
        end
        grid.Cards = {}

        local cat
        for _, entry in ipairs(categories) do
            if entry.key == catKey then cat = entry break end
        end
        if not cat then return end

        for _, id in ipairs(cat.ids) do
            local isSkill = cat.isSkill
            local isSkin = cat.isSkin
            local itemInfo
            if isSkin then
                itemInfo = SkinRegistry().list[id]
            else
                itemInfo = isSkill and config.skillsets[id] or config.items[id]
            end

            local card = vgui.Create("DButton", grid)
            card:SetText("")
            card:SetCursor("hand")
            card.Hover = 0
            card.Think = function(self)
                self.Hover = LerpFT(0.25, self.Hover, self:IsHovered() and 1 or 0)
            end
            card.Paint = function(self, w, h)
                local selected, blocked, tooCostly
                if isSkin then
                    selected = IsSkinOn(id)
                elseif isSkill then
                    selected = state.loadout.skillset == id
                    local old = config.skillsets[state.loadout.skillset]
                    tooCostly = not selected and (Points() + itemInfo.cost - (old and old.cost or 0) > config.maxPoints)
                else
                    selected = IsSelected(id)
                    blocked = IsBlocked(id)
                    tooCostly = not selected and (Points() + itemInfo.cost > config.maxPoints)
                end
                local dim = blocked or tooCostly

                local infoH = U(54)
                surface.SetDrawColor(26, 26, 28, 245)
                surface.DrawRect(0, 0, w, h)
                surface.SetDrawColor(14, 14, 16, 255)
                surface.DrawRect(0, 0, w, h - infoH)

                local artA = dim and 70 or 255
                local mat
                if isSkin then
                    mat = GetSkinArt(id)
                elseif isSkill then
                    mat = GetSkillIcon(id)
                else
                    mat = GetItemIcon(config, id)
                end
                if mat then
                    DrawFitted(mat, U(14), U(10), w - U(28), h - infoH - U(20), artA)
                else
                    local glyph = isSkill and (id == "none" and "-" or string.upper(string.sub(itemInfo.name, 1, 1))) or string.upper(string.sub(itemInfo.name, 1, 1))
                    K.Text(glyph, "ZC_K_Title", w / 2, (h - infoH) / 2, Color(255, 255, 255, dim and 30 or 70), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end

                K.Text(K.Fit(itemInfo.name, "ZC_LO_Name", w - U(84)), "ZC_LO_Name", U(12), h - infoH + U(18), dim and c.dim or c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                local sub
                if isSkin then
                    sub = string.upper(itemInfo.weaponName or "SKIN")
                elseif isSkill then
                    sub = id == "none" and "NO SPECIALTY" or "SKILLSET"
                else
                    sub = string.upper(CATEGORY_NAME[GetItemCategory(id)] or "")
                end
                K.Text(sub, "ZC_LO_Tiny", U(12), h - U(14), c.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

                local ptsCol = selected and c.accent or (dim and c.dim or c.text)
                if isSkin then
                    K.Text("FREE", "ZC_LO_Tiny", w - U(12), h - U(15), ptsCol, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                else
                    K.Text("PTS", "ZC_LO_Tiny", w - U(12), h - U(15), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    surface.SetFont("ZC_LO_Tiny")
                    local ptsW = surface.GetTextSize("PTS")
                    K.Text(tostring(itemInfo.cost), "ZC_LO_Pts", w - U(12) - ptsW - U(5), h - U(16), ptsCol, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                end

                if blocked then
                    surface.SetDrawColor(11, 11, 12, 110)
                    surface.DrawRect(0, 0, w, h)
                    K.Text("CONFLICT", "ZC_LO_Tiny", w - U(10), U(14), c.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                end

                if selected then
                    K.Outline(0, 0, w, h, c.accent, 2)
                    local tag = (isSkill and not isSkin) and "ACTIVE" or "EQUIPPED"
                    surface.SetFont("ZC_LO_Tiny")
                    local tw = surface.GetTextSize(tag)
                    surface.SetDrawColor(255, 74, 43, 255)
                    surface.DrawRect(w - tw - U(18), 2, tw + U(16), U(18))
                    K.Text(tag, "ZC_LO_Tiny", w - U(10), 2 + U(9), c.ink, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                elseif self.Hover > 0.02 then
                    K.Outline(0, 0, w, h, Color(255, 255, 255, 40 + 70 * self.Hover))
                end
                return true
            end
            card.OnCursorEntered = function()
                SetFocus(id, isSkill, isSkin)
            end
            card.DoClick = function()
                SetFocus(id, isSkill, isSkin)
                if isSkin then
                    PickSkin(id)
                elseif isSkill then
                    PickSkillset(id)
                else
                    ToggleItem(id)
                end
            end

            table.insert(grid.Cards, card)
        end

        grid:InvalidateLayout(true)
        scroll:InvalidateLayout(true)
        local vbar = scroll:GetVBar()
        if IsValid(vbar) then vbar:SetScroll(0) end
    end

    BuildCatBar = function()
        for _, child in ipairs(catBar:GetChildren()) do
            child:Remove()
        end

        local x = 0
        for _, cat in ipairs(categories) do
            local btn = vgui.Create("DButton", catBar)
            btn:SetText("")
            btn:SetCursor("hand")
            local label = CATEGORY_NAME[cat.key] or string.upper(cat.key)
            surface.SetFont("ZC_K_Btn")
            local tw = surface.GetTextSize(label)
            btn:SetSize(tw + U(40), U(40))
            btn:SetPos(x, 0)
            x = x + btn:GetWide() + U(4)
            btn.Hover = 0
            btn.Think = function(self)
                self.Hover = LerpFT(0.25, self.Hover, self:IsHovered() and 1 or 0)
            end
            btn.Paint = function(self, w, h)
                local active = catKey == cat.key
                local v = active and 30 or Lerp(self.Hover, 20, 32)
                surface.SetDrawColor(v, v, v + 2, 245)
                surface.DrawRect(0, 0, w, h)
                if active then K.Box(0, h - 2, w, 2, c.accent) end
                K.Text(label, "ZC_K_Btn", w / 2, h / 2 - 1, active and c.text or c.label, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                if CategoryHasSelected(cat) then
                    K.Box(w - U(11), U(7), U(5), U(5), c.accent)
                end
                return true
            end
            btn.DoClick = function()
                surface.PlaySound(K.SoundClick)
                SetCategory(cat.key)
            end
        end
    end

    SetCategory = function(key)
        catKey = key
        lastCategory[roleId] = key
        focus = nil
        BuildGrid()
        RebuildAttach()
    end

    SetRole = function(id)
        roleId = id
        hg.LoadoutLastRole = id

        local isTraits = id == "traits"
        traitsPanel:SetVisible(isTraits)
        mainPanel:SetVisible(not isTraits)
        presetBtn:SetVisible(not isTraits)
        resetBtn:SetVisible(not isTraits)
        saveBtn:SetVisible(not isTraits)

        if isTraits then
            config, state = nil, nil
            return
        end

        config = RoleConfigs[id]
        state = RoleState[id]
        state.loadout = SanitizeLoadout(config, state.loadout)
        categories = GetCategories(config)

        catKey = lastCategory[id]
        local found = false
        for _, entry in ipairs(categories) do
            if entry.key == catKey then found = true end
        end
        if not found then catKey = categories[1] and categories[1].key end

        focus = nil
        BuildCatBar()
        BuildGrid()
        RebuildAttach()
    end

    SetRole(roleId)
end

hg.DrawTraitorLoadout = hg.DrawLoadoutMenu
