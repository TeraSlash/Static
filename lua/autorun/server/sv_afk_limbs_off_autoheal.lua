-- AFK for two minutes (in ANY situation) - or "Nuggify" in the context menu - "nuggifies" a player:
--   * all four limbs are blown off (arms and legs - torso and head stay),
--   * they are healed completely (no bleeding from the stumps, no shock, no unconsciousness),
--   * depression, panic attacks and pain are switched off - for the REST OF THAT LIFE, not only while idle.
--     (Missing limbs make the game add depression every second, and the hunger / pain modules keep adding pain, so
--     the calm is re-applied on every organism tick and the depression module is skipped for nuggified players.)
-- Nothing is undone when you come back: the limbs stay gone until you respawn. While you are idle the healing keeps
-- being applied as well, so an AFK player cannot bleed out.
--
-- Server console variables:
--   hg_afk_limbs_off 1        1 = enabled, 0 = disabled
--   hg_afk_limbs_off_time 120 seconds without any input before it happens
-- Test (super admin, on yourself): hg_afk_limbs_off_test

local cv_enabled = CreateConVar("hg_afk_limbs_off", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY + FCVAR_REPLICATED, "Blow off the limbs of players who are AFK, and keep them healed", 0, 1)
local cv_time = CreateConVar("hg_afk_limbs_off_time", "120", FCVAR_ARCHIVE + FCVAR_NOTIFY + FCVAR_REPLICATED, "Seconds without input before an AFK player loses their limbs", 10, 36000)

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
    -- (runs every tick for every player: an active player is only looked at twice a second)
    local now = CurTime()
    if (ply.AfkLastInput or 0) > now - 0.5 then return end
    if ply:IsBot() then return end

    if cmd:GetButtons() ~= 0
        or cmd:GetForwardMove() ~= 0 or cmd:GetSideMove() ~= 0 or cmd:GetUpMove() ~= 0
        or cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0 or cmd:GetImpulse() ~= 0 then
        ply.AfkLastInput = now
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
    ply.Nuggified = false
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

    -- (a wound that was added a moment ago still has a send queued that would put the old list back on the clients)
    if IsValid(ply) then timer.Remove("WoundsSend" .. ply:EntIndex()) end

    -- (only touch the tables / talk to the clients when there was something to remove)
    if hadWounds then
        org.wounds = {}
        org.arterialwounds = {}
        ply:SetNetVar("wounds", {})
        ply:SetNetVar("arterialwounds", {})
    end
end

-- pain, depression, panic and hunger-pain at zero. This is the part that must hold for the whole life of a nuggified
-- player (it does NOT touch blood, bleeding, brain or health - after coming back they can still be hurt / killed).
local function KeepCalm(ply)
    local org = ply.organism
    if not istable(org) or not org.alive then return end

    -- pain (the amputation pain, hunger pain, jaw / ischemia pain ... all end up in these)
    org.pain, org.painadd, org.avgpain, org.shock, org.hurt, org.hurtadd = 0, 0, 0, 0, 0, 0
    org.nearpainlimit = false
    org.painUnconscious = false
    org.painUnconsciousTime = 0

    -- hunger is a source of pain (and of stomach / heart damage) - an idle player gets very hungry
    org.hungry = 0
    org.hungryDmgCd = CurTime() + 3600

    -- depression, self-harm urges, panic attacks
    org.depression, org.depressionadd, org.depressionBlood = 0, 0, 0
    org.selfharmUntil, org.selfharmPendingUntil = 0, nil
    org.panicattack, org.panicattackadd, org.panicattackActive = 0, 0, false
end

-- heals everything that could kill or hurt an idle player, and keeps depression and panic at zero
local function KeepHealedAndCalm(ply)
    local org = ply.organism
    if not istable(org) or not org.alive then return end

    ClearWounds(ply, org)
    KeepCalm(ply)

    org.blood = 5000
    org.otrub = false
    org.consciousness = 1
    org.disorientation = 0
    org.heartstop = false
    org.brain, org.brainHemorrhage, org.brainBleedRate = 0, 0, 0
    if istable(org.o2) and org.o2.range then org.o2[1] = org.o2.range end
    org.fear, org.fearadd = 0, 0

    if ply:Health() < ply:GetMaxHealth() then ply:SetHealth(ply:GetMaxHealth()) end
end

local WrapDepressionModule

local function BlowOffLimbs(ply, message)
    local org = ply.organism
    if not istable(org) or not org.alive then return false end

    -- from now on the player is "nuggified": calm (no pain / depression / panic) until they respawn
    ply.AfkLimbsGone = true
    ply.Nuggified = true
    WrapDepressionModule()

    -- limbs that are already gone (blown off by hand, an earlier nuggify ...) stay as they are
    local missing, anyGone = {}, false
    for _, limb in ipairs(LIMBS) do
        if org[limb .. "amputated"] then anyGone = true else missing[#missing + 1] = limb end
    end

    -- a clean, fully healed body first (Clear would bring the limbs that are already gone back, so with a
    -- limb missing the body is only healed instead) ...
    if anyGone then
        KeepHealedAndCalm(ply)
        if hg.HealBasicWounds then hg.HealBasicWounds(ply) end
    else
        hg.organism.Clear(org)
    end

    -- ... then the limbs that are still there, one after the other
    for i, limb in ipairs(missing) do
        timer.Simple(0.15 * (i - 1), function()
            if not IsValid(ply) or not ply:Alive() or not istable(ply.organism) then return end
            if ply.organism[limb .. "amputated"] then return end
            pcall(hg.organism.AmputateLimb, ply.organism, limb)
            -- the stumps must not bleed or hurt
            KeepHealedAndCalm(ply)
            if hg.HealBasicWounds then hg.HealBasicWounds(ply) end
        end)
    end

    -- once more after the last limb: the wounds a limb adds are timed up to two seconds ahead and the
    -- bleeding / pain they cause come after the first heal, so the player would be left hurt and bleeding
    for _, delay in ipairs({0.8, 1.6, 3, 5}) do
        timer.Simple(delay, function()
            if not IsValid(ply) or not ply:Alive() or not ply.Nuggified or not istable(ply.organism) then return end
            KeepHealedAndCalm(ply)
            if hg.HealBasicWounds then hg.HealBasicWounds(ply) end
        end)
    end

    ply:ChatPrint(message or "AFK for too long, nuggified.")
    return true
end

-- used by the AFK check and by the "Nuggify" context-menu entry (sh_player_properties.lua)
hg = hg or {}
function hg.NuggifyPlayer(ply, message)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if not istable(ply.organism) or not ply.organism.alive then return false end
    return BlowOffLimbs(ply, message)
end

-- ---------------------------------------------------------------------------------------------
-- keeping a nuggified player calm for the rest of the life
-- ---------------------------------------------------------------------------------------------
-- 1) the depression module is skipped for them (amputated limbs and broken bones would otherwise add depression
--    every single second, and the self-harm / "end it" urges follow from that)
local depressionWrapper
function WrapDepressionModule()
    local modules = hg and hg.organism and hg.organism.module
    local depression = modules and modules.depression
    if not depression or not isfunction(depression[2]) or depression[2] == depressionWrapper then return end

    local original = depression[2]
    depressionWrapper = function(owner, org, timeValue)
        if IsValid(owner) and owner.Nuggified then
            org.depression, org.depressionadd, org.depressionBlood = 0, 0, 0
            if owner.selfharming and hg.organism.EndSelfHarm then pcall(hg.organism.EndSelfHarm, owner) end
            return
        end
        return original(owner, org, timeValue)
    end
    depression[2] = depressionWrapper
end

-- 2) after every organism tick (last in line) the pain / depression / panic values are put back to zero
-- (this runs for every organism ten times a second, so the first check is just one field)
hook.Add("Org Think", "Static_NuggifiedStayCalm", function(owner, org, timeValue)
    if not owner.Nuggified or not owner:IsPlayer() or not owner:Alive() then return end
    KeepCalm(owner)
    -- a nugget does not bleed out: new bleeding is stopped as soon as it shows up
    if (org.bleed or 0) > 0 or (org.internalBleed or 0) > 0 or (org.arteria or 0) > 0
        or (istable(org.wounds) and #org.wounds > 0) or (istable(org.arterialwounds) and #org.arterialwounds > 0) then
        ClearWounds(owner, org)
    end
end, HOOK_MONITOR_LOW)

-- (the module may not exist yet when this file loads, and a lua refresh replaces it: look again now and then)
hook.Add("InitPostEntity", "Static_NuggifiedWrapDepression", WrapDepressionModule)
timer.Create("Static_NuggifiedWrapCheck", 5, 0, WrapDepressionModule)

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
                BlowOffLimbs(ply, "AFK for too long, nuggified.")
                print("[AFK] " .. ply:Nick() .. " was idle for " .. cv_time:GetInt() .. "s: nuggified")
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
