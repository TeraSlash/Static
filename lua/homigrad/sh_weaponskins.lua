-- Weapon skins.
--   * hg.WeaponSkins.list      every skin: which weapon it is for, its material and the card texts of the loadout menu
--   * a player picks skins in the loadout menu (SKINS tab) - it is stored in the userinfo convar "hmcd_weapon_skins"
--     as {weapon_class = skin_id}
--   * the server puts the skin on the weapon (NW string "StaticSkin") every time a player picks one up or is given one,
--     so everybody sees it; a weapon with no skin of the new owner goes back to its normal look
--   * a weapon keeps its skin once it was dropped (or passed to another player): whoever picks it up gets the skin it has
--   * the client puts the skin material on the weapon's world model (hg.ApplyWeaponSkin, called from sh_worldmodel.lua)
--
-- To add a skin: put <name>.vtf / <name>.vmt (VertexLitGeneric) and <name>_ui.vmt (UnlitGeneric, for the menu card) in
-- materials/static/skins and add an entry to the list below.
--
-- The skin textures are one UV atlas of the gun, so the skin replaces the model's gun materials:
--   * "slotMaterials"  {[sub-material number (0-based)] = material}: a different material per slot
--   * "materials"      {[last part of the model's material name] = material}: a different material per named material
--                      (materials of the model that are not listed keep their look)
--   * "slots"          the sub-material numbers (0-based) that get "material"
--   * "bodygroups"     {[bodygroup] = value} kept on the model while the skin is on (for textures that only fit some variants)
--   * "match"          otherwise every material with one of these words in its name gets "material"
--   * none of them:    every material that is not excluded (hands, glass, lasers ...) gets "material"
-- Console command hg_skin_debug (client): prints the material names of the weapon in your hands.

hg = hg or {}

hg.WeaponSkins = {
    order = {"deagle_red", "walther_tan", "walther_redline", "usp_stars", "knife_cyan", "medkit_steak", "m1911_grip", "m45_dark"},
    list = {
        ["deagle_red"] = {
            name = "CODE RED Deagle",
            weapon = "weapon_deagle",
            weaponName = "Desert Eagle",
            material = "static/skins/deagle_red",
            preview = "static/skins/deagle_red_ui",
            -- the body materials of the model (plastic / normal / black / wood / gold / chrome variants); the clip,
            -- tritium sights, grip tape, shells and the annihilator parts keep their own look
            match = {"ur_deagle/deagle"},
            desc = "Code Red finish for the Desert Eagle. Shows on every Desert Eagle you pick up.",
        },
        ["walther_tan"] = {
            name = "Tan Walther",
            weapon = "weapon_p22",
            weaponName = "Walther P22",
            material = "static/skins/walther_tan",
            preview = "static/skins/walther_tan_ui",
            -- the P22 sets its own materials (slot 1 = the frame / grip texture, slot 0 = the rest); the skin is slot 1
            slots = {1},
            desc = "Tan and gunmetal finish for the Walther P22.",
        },
        ["walther_redline"] = {
            name = "Redline Walther",
            weapon = "weapon_p22",
            weaponName = "Walther P22",
            preview = "static/skins/walther_redline_ui",
            slotMaterials = {
                [1] = "static/skins/walther_redline_black",
                [0] = "static/skins/walther_redline_red",
            },
            desc = "Blacked-out frame with red parts for the Walther P22.",
        },
        ["usp_stars"] = {
            name = "Starfall USP",
            weapon = "weapon_hk_usp",
            weaponName = "HK USP",
            preview = "static/skins/usp_stars_ui",
            -- the USP model has three materials (named after the files of the stock content)
            materials = {
                ["usp_weapon"] = "static/skins/usp_stars_weapon",
                ["usp_match"] = "static/skins/usp_stars_match",
                ["usp_suppressor"] = "static/skins/usp_stars_suppressor",
            },
            desc = "Pink star-field finish for the HK USP.",
        },
        ["knife_cyan"] = {
            name = "Cyan Bayonet",
            weapon = "weapon_combatknife",
            weaponName = "M7 Bayonet",
            material = "static/skins/knife_cyan",
            preview = "static/skins/knife_cyan_ui",
            desc = "Cyan finish for the M7 Bayonet.",
        },
        ["m1911_grip"] = {
            name = "Photo Grip M1911",
            weapon = "weapon_m1911",
            weaponName = "Colt M1911",
            material = "static/skins/m1911_grip",
            preview = "static/skins/m1911_grip_ui",
            -- the texture only fits the plain frame and slide (material 0): the M1911 picks other frame / slide variants at
            -- random (bodygroups 0 and 1), which use other materials, so a skinned M1911 is always drawn with the plain ones
            slots = {0},
            bodygroups = {[0] = 0, [1] = 0},
            desc = "Dark finish with a photo on the wooden grip for the Colt M1911.",
        },
        ["m45_dark"] = {
            name = "Blackout Colt M45A1",
            weapon = "weapon_m45",
            weaponName = "Colt M45A1",
            material = "static/skins/m45_dark",
            preview = "static/skins/m45_dark_ui",
            slots = {1, 7, 15},
            bodygroups = {[0] = 0, [1] = 2}, -- what the M45 is created with (see weapon_m45.lua)
            desc = "Dark finish with black checkered grips for the Colt M45A1.",
        },
        ["medkit_steak"] = {
            name = "Steak Dinner Medkit",
            weapon = "weapon_medkit_sh",
            weaponName = "Medkit",
            material = "static/skins/medkit_steak",
            preview = "static/skins/medkit_steak_ui",
            desc = "Green medkit with a steak dinner on the lid.",
        },
    },
}

-- class name -> the class the skins are filed under (a skin can list other class names of the same gun as "alias")
hg.WeaponSkinClass = {}
for _, def in pairs(hg.WeaponSkins.list) do
    for _, other in ipairs(def.alias or {}) do hg.WeaponSkinClass[other] = def.weapon end
end
local function SkinClass(wep) local c = wep:GetClass() return hg.WeaponSkinClass[c] or c end

local EXCLUDE = {"hand", "arms", "glove", "sleeve", "glass", "lens", "laser", "reticle", "holo", "flare"}

function hg.GetWeaponSkinPrefs(ply)
    local prefs = {}
    if not IsValid(ply) then return prefs end
    local raw = ply:GetInfo("hmcd_weapon_skins")
    if isstring(raw) and raw ~= "" then
        local ok, parsed = pcall(util.JSONToTable, raw)
        if ok and istable(parsed) then prefs = parsed end
    end
    return prefs
end

if SERVER then
    util.AddNetworkString("hg_weapon_skins_apply")

    for _, file_name in ipairs({
        "deagle_red.vtf", "deagle_red.vmt", "deagle_red_ui.vmt",
        "walther_tan.vtf", "walther_tan.vmt", "walther_tan_ui.vmt",
        "walther_redline_black.vtf", "walther_redline_black.vmt", "walther_redline_red.vtf", "walther_redline_red.vmt", "walther_redline_ui.vmt",
        "usp_stars_weapon.vtf", "usp_stars_weapon.vmt", "usp_stars_match.vtf", "usp_stars_match.vmt",
        "usp_stars_suppressor.vtf", "usp_stars_suppressor.vmt", "usp_stars_ui.vmt",
        "knife_cyan.vtf", "knife_cyan.vmt", "knife_cyan_ui.vmt",
        "medkit_steak.vtf", "medkit_steak.vmt", "medkit_steak_ui.vmt",
        "m1911_grip.vtf", "m1911_grip.vmt", "m1911_grip_ui.vmt",
        "m45_dark.vtf", "m45_dark.vmt", "m45_dark_ui.vmt",
    }) do
        resource.AddFile("materials/static/skins/" .. file_name)
    end

    -- the skin this player wants on this weapon ("" = none)
    local function SkinFor(ply, wep)
        local class = SkinClass(wep)
        local id = hg.GetWeaponSkinPrefs(ply)[class]
        local def = isstring(id) and hg.WeaponSkins.list[id]
        if def and def.weapon == class then return id end
        return ""
    end

    hook.Add("WeaponEquip", "static_weapon_skins", function(wep, ply)
        if not IsValid(wep) or not IsValid(ply) or not ply:IsPlayer() then return end

        -- a weapon that was dropped (or has been with someone else) keeps the skin it has
        if wep.StaticSkinGiven and (wep.StaticSkinLocked or wep.StaticSkinOwner ~= ply) then
            wep.StaticSkinLocked = true
            wep.StaticSkinOwner = ply
            return
        end

        wep.StaticSkinGiven = true
        wep.StaticSkinOwner = ply
        local want = SkinFor(ply, wep)
        if wep:GetNWString("StaticSkin", "") ~= want then
            wep:SetNWString("StaticSkin", want)
        end
    end)

    hook.Add("PlayerDroppedWeapon", "static_weapon_skins", function(ply, wep)
        if IsValid(wep) and wep.StaticSkinGiven then wep.StaticSkinLocked = true end
    end)

    -- the menu tells the server when the choice changed, so weapons already in hand get it too
    local nextApply = {}
    net.Receive("hg_weapon_skins_apply", function(_, ply)
        if not IsValid(ply) then return end
        if (nextApply[ply] or 0) > CurTime() then return end
        nextApply[ply] = CurTime() + 1

        timer.Simple(0.3, function() -- (the new userinfo has arrived by then)
            if not IsValid(ply) then return end
            for _, wep in ipairs(ply:GetWeapons()) do
                local want = SkinFor(ply, wep)
                if not wep.StaticSkinLocked and wep:GetNWString("StaticSkin", "") ~= want then
                    wep:SetNWString("StaticSkin", want)
                end
            end
        end)
    end)

    hook.Add("PlayerDisconnected", "static_weapon_skins", function(ply) nextApply[ply] = nil end)
    return
end

-- CLIENT -----------------------------------------------------------------------------------------

local function ExcludedMaterial(name)
    for _, word in ipairs(EXCLUDE) do
        if string.find(name, word, 1, true) then return true end
    end
    return false
end

-- the atlas is made for the model the weapon is drawn with in the hands; the plain pickup model (the placeholder in
-- SWEP.WorldModel of weapons that draw another model in the hands) keeps its own look
local function IsPlaceholderModel(wep, modelName)
    local hand = string.lower(wep.WorldModelFake or wep.WorldModelReal or "")
    local placeholder = string.lower(wep.WorldModel or "")
    return hand ~= "" and hand ~= modelName and placeholder == modelName
end

local function LastPart(name)
    return string.lower(string.match(name, "([^/\\]+)$") or name)
end

local function EnforceBodygroups(model, def)
    if not def or not def.bodygroups then return end
    for index, value in pairs(def.bodygroups) do
        local current = model:GetBodygroup(index)
        if current ~= value then
            model.StaticSkinBG = model.StaticSkinBG or {}
            if model.StaticSkinBG[index] == nil then model.StaticSkinBG[index] = current end
            model:SetBodygroup(index, value)
        end
    end
end

-- puts (or takes off) the weapon's skin on its world model; cheap when nothing changed
function hg.ApplyWeaponSkin(wep, model)
    if not IsValid(wep) or not IsValid(model) then return end

    local id = wep:GetNWString("StaticSkin", "")
    local def = id ~= "" and hg.WeaponSkins.list[id] or nil
    local modelName = string.lower(model:GetModel() or "")

    if def and (def.weapon ~= SkinClass(wep) or IsPlaceholderModel(wep, modelName)) then
        def = nil
    end

    local key = def and (id .. "|" .. modelName) or ""

    if model.StaticSkinRetry and CurTime() < model.StaticSkinRetry then return end

    local same = model.StaticSkinApplied == key
    if same then
        -- nothing to do, unless the weapon reset its materials since (some set their own again)
        EnforceBodygroups(model, def)
        local check = model.StaticSkinCheck
        if not check then return end
        local intact = true
        for i = 1, #check do
            if string.lower(model:GetSubMaterial(check[i][1])) ~= check[i][2] then intact = false break end
        end
        if intact then return end
    end
    model.StaticSkinApplied = key

    if not same then
        -- take the previous skin off (only the slots it used), then let the weapon set its own materials again
        if model.StaticSkinSlots then
            for _, i in ipairs(model.StaticSkinSlots) do model:SetSubMaterial(i, "") end
            model.StaticSkinSlots = nil
            if wep.ModelCreated then wep:ModelCreated(model) end
        end
        if model.StaticSkinBG then
            for index, value in pairs(model.StaticSkinBG) do model:SetBodygroup(index, value) end
            model.StaticSkinBG = nil
        end
    end
    model.StaticSkinCheck = nil
    if not def then return end
    EnforceBodygroups(model, def)

    local assign = {} -- {sub-material number, material}
    local test = hg.SkinSlotTest and hg.SkinSlotTest[id] -- set by the console command hg_skin_slots
    if test and def.material then
        for _, i in ipairs(test) do assign[#assign + 1] = {i, def.material} end
    elseif def.slotMaterials then
        for i, mat in pairs(def.slotMaterials) do assign[#assign + 1] = {i, mat} end
    elseif def.materials then
        for i, name in ipairs(model:GetMaterials()) do
            local mat = def.materials[LastPart(name)]
            if mat then assign[#assign + 1] = {i - 1, mat} end
        end
    else
        local picked = {}
        if def.slots then
            for _, i in ipairs(def.slots) do picked[#picked + 1] = i end
        else
            local names = model:GetMaterials()
            if def.match then
                for i, name in ipairs(names) do
                    local lower = string.lower(name)
                    if not ExcludedMaterial(lower) then
                        for _, word in ipairs(def.match) do
                            if string.find(lower, word, 1, true) then picked[#picked + 1] = i - 1 break end
                        end
                    end
                end
            end
            if #picked == 0 then
                for i, name in ipairs(names) do
                    if not ExcludedMaterial(string.lower(name)) then picked[#picked + 1] = i - 1 end
                end
            end
        end
        for _, i in ipairs(picked) do assign[#assign + 1] = {i, def.material} end
    end

    if #assign == 0 then
        -- the model's materials are not there yet: try again in a moment
        model.StaticSkinApplied = nil
        model.StaticSkinRetry = CurTime() + 0.5
        return
    end

    local used, check = {}, {}
    for _, a in ipairs(assign) do
        model:SetSubMaterial(a[1], a[2])
        used[#used + 1] = a[1]
        check[#check + 1] = {a[1], string.lower(a[2])}
    end
    model.StaticSkinSlots = used
    model.StaticSkinCheck = check
end

concommand.Add("hg_skin_debug", function()
    local wep = IsValid(LocalPlayer()) and LocalPlayer():GetActiveWeapon()
    if not IsValid(wep) then print("hold a weapon first") return end
    local model = wep.GetWM and wep:GetWM()
    if not IsValid(model) and modelshuy then model = modelshuy[wep.Model or wep.WorldModel] end -- medkits and the like
    if not IsValid(model) then print("no world model") return end
    local cv = GetConVar("hmcd_weapon_skins")
    print("weapon", wep:GetClass(), "(skin class " .. SkinClass(wep) .. ")", "model", model:GetModel())
    print("skin on this weapon (server):", wep:GetNWString("StaticSkin", ""), "| applied here:", tostring(model.StaticSkinApplied))
    print("your picks:", cv and cv:GetString() or "?")
    print("WorldModelFake", tostring(wep.WorldModelFake), "WorldModelReal", tostring(wep.WorldModelReal), "WorldModel", tostring(wep.WorldModel))
    for i, name in ipairs(model:GetMaterials()) do
        print(i - 1, name, model:GetSubMaterial(i - 1))
    end
    -- apply once more by hand: if the slots are set now, something resets them between two frames
    hg.ApplyWeaponSkin(wep, model)
    local set = {}
    for i = 1, #model:GetMaterials() do
        local sub = model:GetSubMaterial(i - 1)
        if sub ~= "" then set[#set + 1] = (i - 1) .. "=" .. sub end
    end
    print("after applying by hand:", #set > 0 and table.concat(set, "  ") or "(no slot set)")
end)

-- hg_skin_slots 0 7 15   try the skin of the weapon in your hands on only these material numbers (as printed by hg_skin_debug)
-- hg_skin_slots          back to the slots the skin normally uses
concommand.Add("hg_skin_slots", function(_, _, args)
    local wep = IsValid(LocalPlayer()) and LocalPlayer():GetActiveWeapon()
    if not IsValid(wep) then print("hold a weapon first") return end
    local model = wep.GetWM and wep:GetWM()
    if not IsValid(model) and modelshuy then model = modelshuy[wep.Model or wep.WorldModel] end
    if not IsValid(model) then print("no world model") return end
    local id = wep:GetNWString("StaticSkin", "")
    local def = id ~= "" and hg.WeaponSkins.list[id]
    if not def or not def.material then print("this weapon has no single-material skin on it") return end

    hg.SkinSlotTest = hg.SkinSlotTest or {}
    local list = {}
    for _, a in ipairs(args) do
        local n = tonumber(a)
        if n then list[#list + 1] = math.floor(n) end
    end
    hg.SkinSlotTest[id] = #list > 0 and list or nil

    for _, i in ipairs(model.StaticSkinSlots or {}) do model:SetSubMaterial(i, "") end
    model.StaticSkinSlots, model.StaticSkinApplied, model.StaticSkinCheck = nil, nil, nil
    if wep.ModelCreated then wep:ModelCreated(model) end
    hg.ApplyWeaponSkin(wep, model)
    print(id, "on slots:", table.concat(model.StaticSkinSlots or {}, " "))
end)
