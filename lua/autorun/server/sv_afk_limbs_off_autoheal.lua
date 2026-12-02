-- AFK for two minutes (in ANY situation):
--   * all four limbs are blown off (arms and legs - torso and head stay),
--   * you are healed completely, and stay healed (no bleeding from the stumps, no pain, no shock, no unconsciousness),
--   * depression and panic attacks are switched off.
-- Nothing is undone when you come back: the limbs stay gone until you respawn. While you are idle the healing and the
-- "no depression / no panic" keep being applied, so an AFK player cannot bleed out or spiral.
--
-- Server console variables:
--   hg_afk_limbs_off 1        1 = enabled, 0 = disabled
--   hg_afk_limbs_off_time 120 seconds without any input before it happens
-- Test (super admin, on yourself): hg_afk_limbs_off_test

local cv_enabled = CreateConVar("hg_afk_limbs_off", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Blow off the limbs of players who are AFK, and keep them healed", 0, 1)
local cv_time = CreateConVar("hg_afk_limbs_off_time", "120", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Seconds without input before an AFK player loses their limbs", 10, 36000)

local LIMBS = { "larm", "rarm", "lleg", "rleg" }

-- ---------------------------------------------------------------------------------------------
-- ONLY keyboard and mouse input counts - where the player is, or whether they move, never does.
--   * in the game: every key, mouse button and mouse movement the server receives (StartCommand)
--   * in a menu (esc menu, appearance, settings, console ...) the game receives no input at all, so the player's
--     own game reports it (cl_afk_input_report.lua) - using a menu is not being AFK
-- ---------------------------------------------------------------------------------------------
util.AddNetworkString("Static_AfkActive")

net.Receive("Static_AfkActive", function(_, ply)
    if not IsValid(ply) then return end
    -- (at most one report a second is looked at)
    if (ply.AfkLastReport or 0) > CurTime() - 1 then return end
    ply.AfkLastReport = CurTime()
    ply.AfkLastInput = CurTime()
end)

hook.Add("StartCommand", "Static_AfkTrackInput", function(ply, cmd)
    if not IsValid(ply) or ply:IsBot() then return end

    if cmd:GetButtons() ~= 0
        or cmd:GetForwardMove() ~= 0 or cmd:GetSideMove() ~= 0 or cmd:GetUpMove() ~= 0
        or cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0 or cmd:GetImpulse() ~= 0 then
        ply.AfkLastInput = CurTime()
    end
end)

hook.Add("PlayerSay", "Static_AfkTrackChat", function(ply)
    ply.AfkLastInput = CurTime()
end)

hook.Add("PlayerInitialSpawn", "Static_AfkInit", function(ply)
    ply.AfkLastInput = CurTime()
end)

-- a new life starts clean (the organism is rebuilt on spawn, so the limbs are back as well)
hook.Add("PlayerSpawn", "Static_AfkReset", function(ply)
    ply.AfkLimbsGone = false
    ply.AfkLastInput = CurTime()
    ply.AfkForcedUntil = nil
end)

-- ---------------------------------------------------------------------------------------------
-- the actions
-- ---------------------------------------------------------------------------------------------
local function ClearWounds(ply, org)
    local hadWounds = (istable(org.wounds) and #org.wounds > 0) or (istable(org.arterialwounds) and #org.arterialwounds > 0)

    org.bleed = 0
    org.internalBleed = 0
    org.arteria = 0
    org.rarmartery, org.larmartery, org.rlegartery, org.llegartery, org.spineartery = 0, 0, 0, 0, 0
    org.wounds = {}
    org.arterialwounds = {}

    -- (only talk to the clients when there was something to remove)
    if hadWounds then
        ply:SetNetVar("wounds", {})
        ply:SetNetVar("arterialwounds", {})
    end
end

-- heals everything that could kill or hurt an idle player, and keeps depression and panic at zero
local function KeepHealedAndCalm(ply)
    local org = ply.organism
    if not istable(org) or not org.alive then return end

    ClearWounds(ply, org)

    org.blood = 5000
    org.pain, org.painadd, org.avgpain, org.shock, org.hurt, org.hurtadd = 0, 0, 0, 0, 0, 0
    org.nearpainlimit = false
    org.painUnconscious = false
    org.otrub = false
    org.consciousness = 1
    org.disorientation = 0
    org.heartstop = false
    org.brain, org.brainHemorrhage, org.brainBleedRate = 0, 0, 0
    if istable(org.o2) and org.o2.range then org.o2[1] = org.o2.range end

    -- depression, self-harm urges, panic attacks, fear
    org.depression, org.depressionadd, org.depressionBlood = 0, 0, 0
    org.selfharmUntil, org.selfharmPendingUntil = 0, nil
    org.panicattack, org.panicattackadd, org.panicattackActive = 0, 0, false
    org.fear, org.fearadd = 0, 0

    if ply:Health() < ply:GetMaxHealth() then ply:SetHealth(ply:GetMaxHealth()) end
end

local function BlowOffLimbs(ply)
    local org = ply.organism
    if not istable(org) or not org.alive then return end

    -- a clean, fully healed body first ...
    hg.organism.Clear(org)

    -- ... then the limbs, one after the other
    for i, limb in ipairs(LIMBS) do
        timer.Simple(0.15 * (i - 1), function()
            if not IsValid(ply) or not ply:Alive() or not istable(ply.organism) then return end
            pcall(hg.organism.AmputateLimb, ply.organism, limb)
            -- the stumps must not bleed or hurt
            KeepHealedAndCalm(ply)
        end)
    end

    ply.AfkLimbsGone = true
    ply:ChatPrint("[AFK] You were away for " .. math.floor(cv_time:GetFloat() / 60 * 10) / 10 .. " minutes: your limbs were blown off and you were healed.")
    print("[AFK] " .. ply:Nick() .. " was idle for " .. cv_time:GetInt() .. "s: limbs blown off, healed")
end

-- ---------------------------------------------------------------------------------------------
-- twice a second
-- ---------------------------------------------------------------------------------------------
timer.Create("Static_AfkLimbsOff", 0.5, 0, function()
    if not cv_enabled:GetBool() then return end

    local limit = cv_time:GetFloat()
    local now = CurTime()

    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or ply:IsBot() or not ply:Alive() or not istable(ply.organism) then continue end

        ply.AfkLastInput = ply.AfkLastInput or now
        local idle = (now - ply.AfkLastInput) >= limit or (ply.AfkForcedUntil and ply.AfkForcedUntil > now)

        if idle then
            if not ply.AfkLimbsGone then
                BlowOffLimbs(ply)
            else
                KeepHealedAndCalm(ply)
            end
        end
    end
end)

-- test: makes you "AFK" right now for 15 seconds (super admins, on yourself)
concommand.Add("hg_afk_limbs_off_test", function(ply)
    if not IsValid(ply) or not ply:IsSuperAdmin() then return end
    ply.AfkForcedUntil = CurTime() + 15
end)
