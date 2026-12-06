-- Admin tools and messages that belong together:
--   * hg.HealBasicWounds(ply)  "Heal Basic Wounds": stops the bleeding and the pain and puts the basics back in
--                              order (blood, consciousness, broken bones, shock) - limbs that were blown off STAY gone
--   * hg.SlitThroat(ply)       "Slit Throat": cuts the carotid artery, the same cut a suicide urge makes
--   * console commands  heal_basic_wounds [player]   slit_throat [player]   (admins with the tools access;
--                       no name = yourself, a name or part of it, or #userid)
--   * "Your Left Leg was blown off." when one of your limbs is blown off

local LIMB_NAMES = {
    larm = "Left Arm",
    rarm = "Right Arm",
    lleg = "Left Leg",
    rleg = "Right Leg",
}

-- ---------------------------------------------------------------------------------------------
-- Heal Basic Wounds
-- ---------------------------------------------------------------------------------------------
local BONE_AND_ORGAN_DAMAGE = {
    "lleg", "rleg", "larm", "rarm",
    "chest", "pelvis", "spine1", "spine2", "spine3", "skull", "jaw",
    "stomach", "intestines",
}

local DISLOCATIONS = { "llegdislocation", "rlegdislocation", "larmdislocation", "rarmdislocation", "jawdislocation" }

function hg.HealBasicWounds(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end

    local org = ply.organism
    if not istable(org) or not org.alive then return false end

    -- bleeding: every wound, every artery, the inside as well (the stumps of blown off limbs stop bleeding too)
    timer.Remove("WoundsSend" .. ply:EntIndex())
    org.bleed = 0
    org.internalBleed = 0
    org.internalBleedHeal = 0
    org.arteria = 0
    org.rarmartery, org.larmartery, org.rlegartery, org.llegartery, org.spineartery = 0, 0, 0, 0, 0
    org.bleedStart = 0
    org.wounds = {}
    org.arterialwounds = {}
    org.holdWound = nil
    org.holdWoundArterial = nil
    ply:SetNetVar("wounds", {})
    ply:SetNetVar("arterialwounds", {})

    -- pain and shock
    org.pain, org.painadd, org.avgpain, org.shock, org.hurt, org.hurtadd = 0, 0, 0, 0, 0, 0
    org.nearpainlimit = false
    org.painUnconscious = false
    org.painUnconsciousTime = 0

    -- blood, breathing, being awake
    org.blood = 5000
    org.hemotransfusionshock = 0
    org.otrub = false
    org.consciousness = 1
    org.disorientation = 0
    org.heartstop = false
    if istable(org.o2) and org.o2.range then org.o2[1] = org.o2.range end
    org.fear, org.fearadd = 0, 0

    -- broken bones and bruised organs (a limb that is gone keeps its state: it is still gone)
    for _, key in ipairs(BONE_AND_ORGAN_DAMAGE) do
        if org[key] ~= nil and not org[key .. "amputated"] then org[key] = 0 end
    end
    for _, key in ipairs(DISLOCATIONS) do
        if org[key] ~= nil then org[key] = false end
    end

    if ply:Health() < ply:GetMaxHealth() then ply:SetHealth(ply:GetMaxHealth()) end

    -- the clients get the new state (the amputated flags are in it unchanged)
    ply.fullsend = true
    if hg.send_organism then pcall(hg.send_organism, org) end

    return true
end

-- ---------------------------------------------------------------------------------------------
-- Slit Throat
-- ---------------------------------------------------------------------------------------------
function hg.SlitThroat(ply, attacker)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end

    local org = ply.organism
    if not istable(org) or not org.alive or not hg.organism or not hg.organism.input_list then return false end

    local ent = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
    if not IsValid(ent) then return false end

    local neck = ent:LookupBone("ValveBiped.Bip01_Neck1")
    if not neck then return false end

    local matrix = ent:GetBoneMatrix(neck)
    local ang = matrix and matrix:GetAngles() or Angle()
    local _, cutAng = LocalToWorld(vector_origin, Angle(0, -60, 0), vector_origin, ang)

    local dmgInfo = DamageInfo()
    dmgInfo:SetAttacker(IsValid(attacker) and attacker or ply)
    dmgInfo:SetDamageType(DMG_SLASH)

    -- the carotid artery, exactly as a cut to the neck opens it
    hg.organism.input_list["arteria"](org, 0, 5, dmgInfo, nil, -cutAng:Forward())

    for _ = 1, 5 do
        hg.organism.AddWoundManual(ply, 50, VectorRand(-2, 2), cutAng, "ValveBiped.Bip01_Neck1", CurTime() + math.Rand(0, 2))
    end

    ply:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 65, math.random(95, 105))
    org.fear = math.max(org.fear or 0, 1)

    return true
end

-- ---------------------------------------------------------------------------------------------
-- console commands
-- ---------------------------------------------------------------------------------------------
local function HasAccess(ply)
    if not IsValid(ply) then return true end -- the server console
    if ply.ZCTools_GetAccess then return ply:ZCTools_GetAccess() end
    return ply:IsAdmin()
end

local function FindTarget(caller, name)
    if not name or name == "" then
        return IsValid(caller) and caller or nil
    end

    local userid = string.match(name, "^#(%d+)$")
    if userid then return Player(tonumber(userid)) end

    local lowered = string.lower(name)
    local found
    for _, ply in ipairs(player.GetAll()) do
        local nick = string.lower(ply:Nick())
        if nick == lowered then return ply end
        if string.find(nick, lowered, 1, true) then
            if found then return nil, "More than one player matches '" .. name .. "'." end
            found = ply
        end
    end
    return found
end

local function Reply(caller, text)
    if IsValid(caller) then caller:ChatPrint(text) else print(text) end
end

local function AdminCommand(command, action, doneText)
    concommand.Add(command, function(caller, _, args)
        if not HasAccess(caller) then return end

        local target, problem = FindTarget(caller, args[1])
        if not IsValid(target) then
            Reply(caller, problem or ("Usage: " .. command .. " [player name or #userid]"))
            return
        end

        if not action(target, caller) then
            Reply(caller, "Could not do that to " .. target:Nick() .. " (not alive?).")
            return
        end

        Reply(caller, string.format(doneText, target:Nick()))
        print(tostring(IsValid(caller) and caller:Nick() or "console") .. " used " .. command .. " on " .. target:Nick())
    end)
end

AdminCommand("heal_basic_wounds", function(target) return hg.HealBasicWounds(target) end, "Basic wounds of %s healed.")
AdminCommand("slit_throat", function(target, caller) return hg.SlitThroat(target, caller) end, "Slit the throat of %s.")

-- ---------------------------------------------------------------------------------------------
-- "Your Left Leg was blown off."
-- ---------------------------------------------------------------------------------------------
hook.Add("OnAmputateLimb", "Static_LimbBlownOffMessage", function(org, ent, limb)
    local name = LIMB_NAMES[limb]
    if not name or not istable(org) then return end

    local ply = org.owner
    if IsValid(ply) and not ply:IsPlayer() then
        ply = hg.RagdollOwner and hg.RagdollOwner(ply) or nil
    end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end

    -- (one message per limb, shown at once)
    local msg = "Your " .. name .. " was blown off."
    if ply.Thought then
        ply:Thought(msg, 1, "limb_blown_off_" .. limb, 0, Color(255, 120, 120))
    else
        ply:Notify(msg, 1, "limb_blown_off_" .. limb, 0, nil, Color(255, 120, 120))
    end
end)
