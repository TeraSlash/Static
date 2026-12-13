-- Weapon skins.
--   * hg.WeaponSkins.list      every skin: which weapon it is for, its material and the card texts of the loadout menu
--   * a player picks skins in the loadout menu (SKINS tab) - it is stored in the userinfo convar "hmcd_weapon_skins"
--     as {weapon_class = skin_id}
--   * the server puts the skin on the weapon (NW string "StaticSkin") every time a player picks one up or is given one,
--     so everybody sees it; a weapon with no skin of the new owner goes back to its normal look
--   * the client puts the skin material on the weapon's world model (hg.ApplyWeaponSkin, called from sh_worldmodel.lua)
--
-- To add a skin: put <name>.vtf / <name>.vmt (VertexLitGeneric) and <name>_ui.vmt (UnlitGeneric, for the menu card) in
-- materials/static/skins and add an entry to the list below.
--
-- The skin textures are one UV atlas of the gun, so the skin replaces the model's gun materials:
--   * "slots"  the sub-material numbers (0-based) to replace, if the weapon has fixed ones
--   * "match"  otherwise every material with one of these words in its name
--   * neither: every material that is not excluded (hands, glass, lasers ...)
-- Console command hg_skin_debug (client): prints the material names of the weapon in your hands.

hg = hg or {}

hg.WeaponSkins = {
    order = {"deagle_red", "walther_tan"},
    list = {
        ["deagle_red"] = {
            name = "Red Deagle",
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
    },
}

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

    resource.AddFile("materials/static/skins/deagle_red.vtf")
    resource.AddFile("materials/static/skins/deagle_red.vmt")
    resource.AddFile("materials/static/skins/deagle_red_ui.vmt")
    resource.AddFile("materials/static/skins/walther_tan.vtf")
    resource.AddFile("materials/static/skins/walther_tan.vmt")
    resource.AddFile("materials/static/skins/walther_tan_ui.vmt")

    -- the skin this player wants on this weapon ("" = none)
    local function SkinFor(ply, wep)
        local id = hg.GetWeaponSkinPrefs(ply)[wep:GetClass()]
        local def = isstring(id) and hg.WeaponSkins.list[id]
        if def and def.weapon == wep:GetClass() then return id end
        return ""
    end

    hook.Add("WeaponEquip", "static_weapon_skins", function(wep, ply)
        if not IsValid(wep) or not IsValid(ply) or not ply:IsPlayer() then return end
        local want = SkinFor(ply, wep)
        if wep:GetNWString("StaticSkin", "") ~= want then
            wep:SetNWString("StaticSkin", want)
        end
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
                if wep:GetNWString("StaticSkin", "") ~= want then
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

-- puts (or takes off) the weapon's skin on its world model; cheap when nothing changed
function hg.ApplyWeaponSkin(wep, model)
    if not IsValid(wep) or not IsValid(model) then return end

    local id = wep:GetNWString("StaticSkin", "")
    local def = id ~= "" and hg.WeaponSkins.list[id] or nil

    -- the atlas is made for the model the weapon uses in the hands; the plain pickup model keeps its own look
    if def then
        local wanted = string.lower(wep.WorldModelFake or wep.WorldModel or "")
        if def.weapon ~= wep:GetClass() or string.lower(model:GetModel() or "") ~= wanted then
            def = nil
        end
    end

    local key = def and id or ""
    if model.StaticSkinApplied == key then return end
    model.StaticSkinApplied = key

    -- take the previous skin off (only the slots it used), then let the weapon set its own materials again
    if model.StaticSkinSlots then
        for _, i in ipairs(model.StaticSkinSlots) do model:SetSubMaterial(i, "") end
        model.StaticSkinSlots = nil
        if wep.ModelCreated then wep:ModelCreated(model) end
    end
    if not def then return end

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

    for _, i in ipairs(picked) do
        model:SetSubMaterial(i, def.material)
    end
    model.StaticSkinSlots = picked
end

concommand.Add("hg_skin_debug", function()
    local wep = IsValid(LocalPlayer()) and LocalPlayer():GetActiveWeapon()
    if not IsValid(wep) or not wep.GetWM then print("hold a weapon first") return end
    local model = wep:GetWM()
    if not IsValid(model) then print("no world model") return end
    print("weapon", wep:GetClass(), "model", model:GetModel(), "skin", wep:GetNWString("StaticSkin", ""))
    for i, name in ipairs(model:GetMaterials()) do
        print(i - 1, name, model:GetSubMaterial(i - 1))
    end
end)
